//
//  SellerOrder.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// One seller's share of a buyer's order (`SellerOrder` in docs/API.md §7.3).
nonisolated struct SellerOrder: Identifiable, Hashable, Sendable {
  let id: String
  /// The buyer's `Order.id`; also the path parameter of `PATCH /me/seller/orders/:orderId`.
  let orderId: String
  let buyer: UserSummary
  let items: [OrderItem]
  let subtotalMinor: Int
  let currency: String
  var status: OrderStatus
  let shippingAddress: Address?
  var trackingNumber: String?
  let createdAt: Date
  var updatedAt: Date

  var subtotal: Money { Money(minorUnits: subtotalMinor, currency: currency) }
  var number: String { Order.number(for: orderId) }
  var itemCount: Int { items.reduce(0) { $0 + $1.quantity } }
  /// Needs the seller's attention (paid but not yet shipped/delivered).
  var isOpen: Bool { status == .paid || status == .shipped }
  /// Has a shipping address, i.e. contains physical goods.
  var needsShipping: Bool { shippingAddress != nil }

  /// Status changes a seller can make from the current state.
  var allowedTransitions: [OrderStatus] {
    switch status {
    case .paid: return needsShipping ? [.shipped, .delivered, .cancelled] : [.delivered, .cancelled]
    case .shipped: return [.delivered]
    /// Unpaid slices belong to the payment flow (the server answers 409); they expire on their own.
    case .delivered, .cancelled, .refunded, .pendingPayment: return []
    }
  }
}

/// Body of `PATCH /me/seller/orders/:orderId`.
nonisolated struct SellerOrderUpdate: Hashable, Sendable {
  var status: OrderStatus
  var trackingNumber: String?
}

/// Revenue and workload numbers for the seller dashboard.
nonisolated struct SellerStats: Hashable, Sendable {
  var activeProducts: Int
  var inactiveProducts: Int
  var openOrders: Int
  var revenueThisMonth: Money

  static let empty = SellerStats(activeProducts: 0, inactiveProducts: 0, openOrders: 0, revenueThisMonth: .zero())
}
