//
//  Order.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Shipping address (`Address` in docs/API.md §7.4). `country` is ISO-3166 alpha-2.
nonisolated struct Address: Hashable, Sendable {
  var fullName: String
  var phone: String
  var line1: String
  var line2: String?
  var city: String
  var country: String
  var postalCode: String?

  static let empty = Address(fullName: "", phone: "", line1: "", line2: nil, city: "", country: "JO", postalCode: nil)

  /// One-line summary, e.g. "12 Rainbow St, Amman, JO".
  var singleLine: String {
    [line1, line2, city, postalCode, country]
      .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }
}

nonisolated enum OrderStatus: String, CaseIterable, Identifiable, Hashable, Sendable {
  case pendingPayment, paid, shipped, delivered, cancelled, refunded

  var id: String { rawValue }

  var title: String {
    switch self {
    case .pendingPayment: return String(localized: "Awaiting payment")
    case .paid: return String(localized: "Confirmed")
    case .shipped: return String(localized: "Shipped")
    case .delivered: return String(localized: "Delivered")
    case .cancelled: return String(localized: "Cancelled")
    case .refunded: return String(localized: "Refunded")
    }
  }

  var symbolName: String {
    switch self {
    case .pendingPayment: return "creditcard"
    case .paid: return "checkmark.seal.fill"
    case .shipped: return "shippingbox.fill"
    case .delivered: return "house.fill"
    case .cancelled: return "xmark.circle.fill"
    case .refunded: return "arrow.uturn.backward.circle.fill"
    }
  }

  /// Happy-path progression, used by the status timeline.
  static let timeline: [OrderStatus] = [.pendingPayment, .paid, .shipped, .delivered]

  var isTerminal: Bool { self == .delivered || self == .cancelled || self == .refunded }
  var isCancelledOrRefunded: Bool { self == .cancelled || self == .refunded }
}

/// Refund state of a cancelled seller slice (`SellerOrder.refundStatus` in docs/API.md §7.3).
nonisolated enum RefundStatus: String, CaseIterable, Hashable, Sendable {
  case none, required, refunded

  var title: String {
    switch self {
    case .none: return ""
    case .required: return String(localized: "Refund pending")
    case .refunded: return String(localized: "Refunded")
    }
  }
}

/// A line of a placed order: a price snapshot, independent of later product edits.
/// `productId` / `sellerId` become `nil` if the product or seller is deleted later.
nonisolated struct OrderItem: Identifiable, Hashable, Sendable {
  let productId: String?
  let title: String
  let imageURL: String?
  let unitPriceMinor: Int
  let quantity: Int
  let sellerId: String?

  var id: String { "\(sellerId ?? "-")|\(productId ?? title)" }
}

/// A buyer's order (`Order` in docs/API.md §7.4).
nonisolated struct Order: Identifiable, Hashable, Sendable {
  let id: String
  let items: [OrderItem]
  let subtotalMinor: Int
  let shippingMinor: Int
  let totalMinor: Int
  let currency: String
  var status: OrderStatus
  let shippingAddress: Address?
  /// Money owed back for cancelled (paid) seller slices that hasn't been refunded yet.
  var refundPendingMinor: Int = 0
  let createdAt: Date
  var updatedAt: Date

  var subtotal: Money { Money(minorUnits: subtotalMinor, currency: currency) }
  var shipping: Money { Money(minorUnits: shippingMinor, currency: currency) }
  var total: Money { Money(minorUnits: totalMinor, currency: currency) }
  var refundPending: Money { Money(minorUnits: refundPendingMinor, currency: currency) }

  /// "Refund pending" while money is owed back, "Refunded" once the whole order was refunded.
  var refundLabel: String? {
    if refundPendingMinor > 0 { return RefundStatus.required.title }
    return status == .refunded ? RefundStatus.refunded.title : nil
  }
  var itemCount: Int { items.reduce(0) { $0 + $1.quantity } }

  /// Short human-friendly reference, e.g. `DL-8B1E6A52`.
  var number: String { Order.number(for: id) }

  static func number(for id: String) -> String {
    let compact = id.replacingOccurrences(of: "-", with: "")
    return "DL-" + compact.prefix(8).uppercased()
  }
}

nonisolated enum PaymentStatus: String, Hashable, Sendable {
  case requiresAction, succeeded, failed
}

/// Payment intent from the external provider (`Payment` in docs/API.md §7.4). Never In-App Purchase.
nonisolated struct Payment: Hashable, Sendable {
  let provider: String
  let status: PaymentStatus
  let clientSecret: String?
  let redirectURL: String?
}

/// Response of `POST /me/orders`.
nonisolated struct CheckoutResult: Hashable, Sendable {
  let order: Order
  let payment: Payment
}
