//
//  Entitlement.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// A digital item the user owns, granted by the server after verifying an App Store transaction
/// (`Entitlement` in docs/API.md §7.5).
nonisolated struct Entitlement: Hashable, Sendable {
  /// Dalil `Product.id`.
  let productId: String
  let appStoreProductId: String
  let originalTransactionId: String
  let purchasedAt: Date
  /// Subscriptions only.
  let expiresAt: Date?

  func isActive(at date: Date = .now) -> Bool {
    expiresAt.map { $0 > date } ?? true
  }
}

/// App Store details of a digital product, already localized by StoreKit (no StoreKit types).
nonisolated struct AppStoreProductInfo: Hashable, Sendable {
  let appStoreProductId: String
  let displayName: String
  /// Localized price, e.g. "$4.99".
  let displayPrice: String
  /// e.g. "month" for an auto-renewable subscription; `nil` otherwise.
  let subscriptionPeriod: String?
}

/// Result of a digital purchase.
nonisolated enum PurchaseOutcome: Hashable, Sendable {
  /// Verified by Apple and granted by our server.
  case purchased
  /// Awaiting approval (Ask to Buy, SCA…); granted later via transaction updates.
  case pending
  case cancelled
}
