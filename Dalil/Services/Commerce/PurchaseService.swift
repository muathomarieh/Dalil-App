//
//  PurchaseService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

/// Dalil digital items through In-App Purchase (docs/API.md §7.5).
/// Flow: StoreKit purchase (`appAccountToken` = Dalil user id) → verified JWS → `apple-entitlements` Edge Function
/// → backend grants → finish the transaction.
/// A transaction is finished **only** after the server granted it, so nothing paid for is ever lost.
@Observable
final class PurchaseService: PurchaseServiceProtocol {

  // MARK: - Properties
  private(set) var ownedProductIds: Set<String> = []

  // MARK: - Dependencies
  @ObservationIgnored private let appStore: AppStoreClientProtocol
  @ObservationIgnored private let entitlements: EntitlementRepositoryProtocol

  // MARK: - Private Properties
  @ObservationIgnored private var updatesTask: Task<Void, Never>?
  /// appStoreProductId → info, cached for the session.
  @ObservationIgnored private var infoCache: [String: AppStoreProductInfo] = [:]

  // MARK: - Init
  init(appStore: AppStoreClientProtocol, entitlements: EntitlementRepositoryProtocol) {
    self.appStore = appStore
    self.entitlements = entitlements
  }

  // MARK: - Lifecycle

  func start() {
    guard updatesTask == nil else { return }
    let updates = appStore.transactionUpdates()
    updatesTask = Task { [weak self] in
      for await transaction in updates {
        try? await self?.grant(transaction)
      }
    }
  }

  func refreshEntitlements() async {
    if let granted = try? await entitlements.list() {
      apply(granted)
    }
    for transaction in await appStore.unfinishedTransactions() {
      try? await grant(transaction)
    }
  }

  func reset() {
    ownedProductIds = []
  }

  // MARK: - Catalog

  func storeInfo(for products: [Product]) async -> [String: AppStoreProductInfo] {
    let ids = products.compactMap(\.appStoreProductId)
    let missing = ids.filter { infoCache[$0] == nil }
    if !missing.isEmpty, let fetched = try? await appStore.products(for: missing) {
      for info in fetched {
        infoCache[info.appStoreProductId] = info
      }
    }
    return infoCache.filter { ids.contains($0.key) }
  }

  // MARK: - Purchase

  func purchase(_ product: Product, accountId: String?) async throws -> PurchaseOutcome {
    guard product.isDigital, let appStoreProductId = product.appStoreProductId else {
      throw CommerceError.invalid(reason: String(localized: "Only Dalil digital items are bought through the App Store."))
    }
    let token = accountId.flatMap(UUID.init(uuidString:))
    switch try await appStore.purchase(appStoreProductId: appStoreProductId, appAccountToken: token) {
    case .success(let transaction):
      try await grant(transaction)
      return .purchased
    case .pending:
      return .pending
    case .cancelled:
      return .cancelled
    }
  }

  func restorePurchases() async throws {
    try await appStore.sync()
    await refreshEntitlements()
  }

  // MARK: - Helpers

  /// Server first, then finish. If the server call fails the transaction stays unfinished and is retried later.
  private func grant(_ transaction: AppStoreTransaction) async throws {
    let granted: [Entitlement]
    do {
      granted = try await entitlements.submitAppleTransaction(signedTransaction: transaction.jwsRepresentation)
    } catch DataError.conflict {
      throw CommerceError.invalid(reason: String(localized: "This purchase is linked to a different Dalil account."))
    } catch DataError.forbidden {
      throw CommerceError.invalid(reason: String(localized: "This purchase was made while signed in to another Dalil account."))
    }
    apply(granted)
    await transaction.finish()
  }

  private func apply(_ granted: [Entitlement]) {
    ownedProductIds = Set(granted.filter { $0.isActive() }.map(\.productId))
  }
}
