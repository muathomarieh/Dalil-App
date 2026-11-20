//
//  CommerceRepositoryProtocols.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// docs/API.md §7 Store. Domain models only; implementations throw `DataError`.
// `Supabase*Repository` talks to the backend, `InMemory*Repository` backs previews, tests and the offline fallback.

// MARK: - Store Repository Protocol (§7.2)
protocol StoreRepositoryProtocol: Sendable {
  func config() async throws -> StoreConfig
  func home() async throws -> StoreHome
  func products(_ query: ProductQuery, cursor: String?, limit: Int) async throws -> Page<Product>
  func product(id: String) async throws -> Product
  func seller(id: String) async throws -> SellerProfile
}

// MARK: - Seller Repository Protocol (§7.3)
protocol SellerRepositoryProtocol: Sendable {
  /// The caller's storefront; throws `DataError.notFound` if not created yet.
  func myProfile() async throws -> SellerProfile
  func upsertProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile
  /// Includes inactive listings.
  func myProducts(cursor: String?, limit: Int) async throws -> Page<Product>
  func createProduct(_ draft: ProductDraft) async throws -> Product
  func updateProduct(id: String, _ update: ProductUpdate) async throws -> Product
  /// Soft delete (`isActive = false`).
  func deleteProduct(id: String) async throws
  func orders(status: OrderStatus?, cursor: String?, limit: Int) async throws -> Page<SellerOrder>
  /// `orderId` is the buyer's `Order.id`.
  func updateOrder(orderId: String, _ update: SellerOrderUpdate) async throws -> SellerOrder
  /// Dashboard numbers for the current month (`GET /me/seller/stats`).
  func stats() async throws -> SellerStats
}

// MARK: - Cart Repository Protocol (§7.4)
protocol CartRepositoryProtocol: Sendable {
  func cart() async throws -> Cart
  /// Sets the quantity of one line (0 removes it) and returns the server's cart.
  func setQuantity(_ quantity: Int, productId: String) async throws -> Cart
  func clear() async throws
}

// MARK: - Order Repository Protocol (§7.4)
protocol OrderRepositoryProtocol: Sendable {
  /// Places an order from the current cart. Same `idempotencyKey` → same order.
  func create(shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult
  func list(cursor: String?, limit: Int) async throws -> Page<Order>
  func get(id: String) async throws -> Order
  func confirmPayment(orderId: String, providerReference: String?) async throws -> Order
}

// MARK: - Entitlement Repository Protocol (§7.5)
protocol EntitlementRepositoryProtocol: Sendable {
  /// Sends a StoreKit 2 JWS for verification; the server grants and returns all entitlements.
  func submitAppleTransaction(signedTransaction: String) async throws -> [Entitlement]
  func list() async throws -> [Entitlement]
}
