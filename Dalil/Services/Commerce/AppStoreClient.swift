//
//  AppStoreClient.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import StoreKit

// The only file that imports StoreKit. `PurchaseService` talks to `AppStoreClientProtocol`, so
// StoreKit types never reach ViewModels or Views, and tests/previews can swap the client.

/// A Verified App Store transaction, reduced to what our server needs.
nonisolated struct AppStoreTransaction: Sendable {
  let appStoreProductId: String
  let originalTransactionId: String
  /// The StoreKit 2 JWS, sent to the `apple-entitlements` Edge Function.
  let jwsRepresentation: String
  /// Marks the transaction finished. Call only after the server granted it.
  let finish: @Sendable () async -> Void
}

nonisolated enum AppStorePurchaseResult: Sendable {
  case success(AppStoreTransaction)
  case pending
  case cancelled
}

protocol AppStoreClientProtocol: Sendable {
  func products(for ids: [String]) async throws -> [AppStoreProductInfo]
  /// Throws `CommerceError.productUnavailable` / `.purchaseNotVerified`.
  func purchase(appStoreProductId: String, appAccountToken: UUID?) async throws -> AppStorePurchaseResult
  /// Verified transactions that arrive outside a purchase call (renewals, Ask to Buy, other devices).
  func transactionUpdates() -> AsyncStream<AppStoreTransaction>
  /// Verified transactions not yet finished (e.g. the app quit before the server granted).
  func unfinishedTransactions() async -> [AppStoreTransaction]
  /// Forces a sync with the App Store (Restore Purchases); may prompt for the Apple ID password.
  func sync() async throws
}

// MARK: - StoreKit 2

final class StoreKitClient: AppStoreClientProtocol {

  func products(for ids: [String]) async throws -> [AppStoreProductInfo] {
    guard !ids.isEmpty else { return [] }
    return try await StoreKit.Product.products(for: Set(ids)).map(Self.info)
  }

  func purchase(appStoreProductId: String, appAccountToken: UUID?) async throws -> AppStorePurchaseResult {
    guard let product = try await StoreKit.Product.products(for: [appStoreProductId]).first else {
      throw CommerceError.productUnavailable
    }
    var options: Set<StoreKit.Product.PurchaseOption> = []
    if let appAccountToken {
      options.insert(.appAccountToken(appAccountToken))
    }
    switch try await product.purchase(options: options) {
    case .success(let verification):
      guard let transaction = Self.verified(verification) else { throw CommerceError.purchaseNotVerified }
      return .success(transaction)
    case .pending:
      return .pending
    case .userCancelled:
      return .cancelled
    @unknown default:
      return .cancelled
    }
  }

  func transactionUpdates() -> AsyncStream<AppStoreTransaction> {
    AsyncStream { continuation in
      let task = Task.detached {
        for await verification in Transaction.updates {
          if let transaction = Self.verified(verification) {
            continuation.yield(transaction)
          }
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  func unfinishedTransactions() async -> [AppStoreTransaction] {
    var transactions: [AppStoreTransaction] = []
    for await verification in Transaction.unfinished {
      if let transaction = Self.verified(verification) {
        transactions.append(transaction)
      }
    }
    return transactions
  }

  func sync() async throws {
    try await AppStore.sync()
  }

  // MARK: - Helpers

  /// Unverified transactions are ignored (never granted, never finished).
  private nonisolated static func verified(_ result: VerificationResult<StoreKit.Transaction>) -> AppStoreTransaction? {
    guard case .verified(let transaction) = result else { return nil }
    return AppStoreTransaction(
      appStoreProductId: transaction.productID,
      originalTransactionId: String(transaction.originalID),
      jwsRepresentation: result.jwsRepresentation,
      finish: { await transaction.finish() }
    )
  }

  private static func info(_ product: StoreKit.Product) -> AppStoreProductInfo {
    AppStoreProductInfo(
      appStoreProductId: product.id,
      displayName: product.displayName,
      displayPrice: product.displayPrice,
      subscriptionPeriod: product.subscription.map { period(of: $0.subscriptionPeriod) }
    )
  }

  private static func period(of period: StoreKit.Product.SubscriptionPeriod) -> String {
    let count = period.value
    switch period.unit {
    case .day: return count == 1 ? String(localized: "day") : String(localized: "\(count) days")
    case .week: return count == 1 ? String(localized: "week") : String(localized: "\(count) weeks")
    case .month: return count == 1 ? String(localized: "month") : String(localized: "\(count) months")
    case .year: return count == 1 ? String(localized: "year") : String(localized: "\(count) years")
    @unknown default: return String(localized: "period")
    }
  }
}

// MARK: - Preview / Offline

/// Simulates the App Store for previews and tests: every purchase succeeds with a fake JWS
/// whose payload `InMemoryEntitlementRepository` can read.
final class PreviewAppStoreClient: AppStoreClientProtocol {

  private let catalog: [String: AppStoreProductInfo]

  init(catalog: [AppStoreProductInfo] = PreviewAppStoreClient.defaultCatalog) {
    self.catalog = Dictionary(uniqueKeysWithValues: catalog.map { ($0.appStoreProductId, $0) })
  }

  func products(for ids: [String]) async throws -> [AppStoreProductInfo] {
    ids.compactMap { catalog[$0] }
  }

  func purchase(appStoreProductId: String, appAccountToken: UUID?) async throws -> AppStorePurchaseResult {
    guard catalog[appStoreProductId] != nil else { throw CommerceError.productUnavailable }
    return .success(Self.transaction(for: appStoreProductId))
  }

  func transactionUpdates() -> AsyncStream<AppStoreTransaction> {
    AsyncStream { _ in }
  }

  func unfinishedTransactions() async -> [AppStoreTransaction] { [] }

  func sync() async throws {}

  /// A fake (unsigned) JWS for `appStoreProductId`.
  nonisolated static func transaction(for appStoreProductId: String, finish: @escaping @Sendable () async -> Void = {}) -> AppStoreTransaction {
    let transactionId = String(UInt64.random(in: 2_000_000_000_000_000...2_999_999_999_999_999))
    let payload = #"{"productId":"\#(appStoreProductId)","originalTransactionId":"\#(transactionId)","purchaseDate":\#(Int(Date().timeIntervalSince1970 * 1000))}"#
    let encoded = Data(payload.utf8).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    return AppStoreTransaction(
      appStoreProductId: appStoreProductId,
      originalTransactionId: transactionId,
      jwsRepresentation: "eyJhbGciOiJub25lIn0.\(encoded).preview",
      finish: finish
    )
  }

  static let defaultCatalog: [AppStoreProductInfo] = [
    AppStoreProductInfo(appStoreProductId: "com.dalil.ar.petra.premium", displayName: "Petra Premium AR Tour", displayPrice: "$3.99", subscriptionPeriod: nil),
    AppStoreProductInfo(appStoreProductId: "com.dalil.ar.jerash.premium", displayName: "Jerash Time Travel AR", displayPrice: "$3.49", subscriptionPeriod: nil),
    AppStoreProductInfo(appStoreProductId: "com.dalil.guide.amman.food", displayName: "Amman Food Guide", displayPrice: "$2.99", subscriptionPeriod: nil),
    AppStoreProductInfo(appStoreProductId: "com.dalil.guide.wadirum.nightsky", displayName: "Wadi Rum Night Sky Guide", displayPrice: "$1.99", subscriptionPeriod: nil),
    AppStoreProductInfo(appStoreProductId: "com.dalil.cosmetic.frame.golden", displayName: "Golden Profile Frame", displayPrice: "$1.49", subscriptionPeriod: nil),
    AppStoreProductInfo(appStoreProductId: "com.dalil.pro.monthly", displayName: "Dalil Pro", displayPrice: "$5.99", subscriptionPeriod: "month")
  ]
}
