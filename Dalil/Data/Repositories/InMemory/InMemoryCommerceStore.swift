//
//  InMemoryCommerceStore.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Commerce state behind the in-memory store repositories. Shares users and the signed-in user
/// with `InMemoryStore`, and applies the same rules the server enforces (docs/API.md §7).
@MainActor
final class InMemoryCommerceStore {

  // MARK: - Properties
  let base: InMemoryStore
  var sellers: [SellerProfile]
  /// Stored without viewer state; `isOwned` is derived from `entitlements`.
  var products: [Product]
  /// userId → cart lines in insertion order
  var carts: [String: [CartLine]] = [:]
  var orders: [StoredOrder] = []
  var sellerOrders: [SellerOrder] = []
  /// userId → entitlements
  var entitlements: [String: [Entitlement]] = [:]
  /// "userId|idempotencyKey" → result, so a retried checkout returns the same order.
  var checkouts: [String: CheckoutResult] = [:]
  /// Flat shipping per seller with physical goods (2.500 JOD), like the server.
  var shippingFlatMinor = 2_500

  struct CartLine: Hashable {
    let productId: String
    var quantity: Int
  }

  struct StoredOrder: Hashable {
    let buyerId: String
    var order: Order
  }

  var currentUserId: String? { base.currentUserId }

  // MARK: - Init
  init(base: InMemoryStore, sellers: [SellerProfile] = [], products: [Product] = []) {
    self.base = base
    self.sellers = sellers
    self.products = products
  }

  // MARK: - Users

  func requireUser() throws -> UserModel {
    try base.requireCurrentUser()
  }

  /// The signed-in Business user's storefront: 403 for travelers, 404 before it's created.
  func requireSeller() throws -> SellerProfile {
    let user = try requireUser()
    guard user.userType == .Business else { throw DataError.forbidden }
    guard let seller = sellers.first(where: { $0.userId == user.id }) else { throw DataError.notFound }
    return seller
  }

  // MARK: - Views

  /// A product as seen by the current user.
  func view(of product: Product) -> Product {
    var product = product
    if let sellerId = product.seller?.id, let seller = sellers.first(where: { $0.id == sellerId }) {
      product.seller = seller.summary
    }
    if product.isDigital, let userId = currentUserId {
      product.isOwned = (entitlements[userId] ?? []).contains { $0.productId == product.id && $0.isActive() }
    } else {
      product.isOwned = false
    }
    return product
  }

  func cart(for userId: String) -> Cart {
    let items = (carts[userId] ?? []).compactMap { line -> CartItem? in
      guard let product = products.first(where: { $0.id == line.productId }) else { return nil }
      return CartItem(product: view(of: product), quantity: line.quantity)
    }
    return Cart(items: items, currency: items.first?.product.currency ?? Money.defaultCurrency)
  }

  func refreshProductCount(sellerId: String) {
    guard let index = sellers.firstIndex(where: { $0.id == sellerId }) else { return }
    sellers[index].productCount = products.filter { $0.seller?.id == sellerId && $0.isActive }.count
  }

  /// Rolls one seller's status change up to the buyer's order.
  func syncOrderStatus(orderId: String) {
    guard let index = orders.firstIndex(where: { $0.order.id == orderId }) else { return }
    let slices = sellerOrders.filter { $0.orderId == orderId }
    let statuses = slices.map(\.status)
    guard !statuses.isEmpty else { return }

    let status: OrderStatus
    if statuses.allSatisfy({ $0 == .cancelled }) {
      status = slices.allSatisfy { $0.refundStatus == .refunded } ? .refunded : .cancelled
    } else if statuses.allSatisfy({ $0 == .delivered || $0 == .cancelled }) {
      status = .delivered
    } else if statuses.contains(where: { $0 == .shipped || $0 == .delivered }) {
      status = .shipped
    } else {
      status = statuses.contains(.paid) ? .paid : orders[index].order.status
    }
    orders[index].order.status = status
    orders[index].order.updatedAt = Date()
  }
}
