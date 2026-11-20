//
//  CommerceDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// camelCase API JSON (docs/API.md §7) as returned by the Store RPCs (`store_config`, `my_order`,
// `seller_orders`, `seller_update_order`, `seller_stats`) and the Edge Functions (`checkout`,
// `apple-entitlements`). Table rows (snake_case) are in `StoreRowDTOs.swift`.
// Enum-like fields stay `String` and are mapped with a fallback.

/// Result of `rpc/store_config`.
nonisolated struct StoreConfigDTO: Codable, Sendable {
  let checkoutEnabled: Bool
  let paymentProvider: String
  let currencies: [String]
}

/// Result of `rpc/seller_stats`.
nonisolated struct SellerStatsDTO: Codable, Sendable {
  let activeProducts: Int
  let inactiveProducts: Int
  let openOrders: Int
  let revenueThisMonthMinor: Int
  let currency: String
}

// MARK: - Orders

/// `Address`; also the shape of the `orders.shipping_address` jsonb column.
nonisolated struct AddressDTO: Codable, Sendable {
  let fullName: String
  let phone: String
  let line1: String
  let line2: String?
  let city: String
  let country: String
  let postalCode: String?
}

nonisolated struct OrderItemDTO: Codable, Sendable {
  /// `nil` once the product or seller is deleted.
  let productId: String?
  let title: String
  /// Snapshot of the product's first image: a `product-images` path, a URL or an asset name.
  let imageURL: String?
  let unitPriceMinor: Int
  let quantity: Int
  let sellerId: String?
}

nonisolated struct OrderDTO: Codable, Sendable {
  let id: String
  let items: [OrderItemDTO]
  let subtotalMinor: Int
  let shippingMinor: Int
  let totalMinor: Int
  let currency: String
  let status: String
  let shippingAddress: AddressDTO?
  /// Owed back for cancelled paid slices the provider has not refunded yet; `0` when nothing is pending.
  let refundPendingMinor: Int
  let createdAt: Date
  let updatedAt: Date
}

nonisolated struct PaymentDTO: Codable, Sendable {
  let provider: String
  let status: String
  let clientSecret: String?
  let redirectURL: String?
}

/// Response of the `checkout` Edge Function (`POST /checkout`).
nonisolated struct CheckoutResponseDTO: Codable, Sendable {
  let order: OrderDTO
  let payment: PaymentDTO
}

/// `SellerOrder.buyer` as `seller_order_json` builds it: a storage path, not a URL.
nonisolated struct SellerOrderBuyerDTO: Codable, Sendable {
  let id: String
  let displayName: String
  let avatarPath: String?
  let level: Int
}

nonisolated struct SellerOrderDTO: Codable, Sendable {
  let id: String
  let orderId: String
  /// Omitted once the buyer deleted their account.
  let buyer: SellerOrderBuyerDTO?
  let items: [OrderItemDTO]
  let subtotalMinor: Int
  let currency: String
  let status: String
  /// `none` | `required` | `refunded`.
  let refundStatus: String
  /// Only `city` + `country` are left once the buyer deleted their account.
  let shippingAddress: AddressDTO?
  let trackingNumber: String?
  let createdAt: Date
  let updatedAt: Date
}

/// Body of the `checkout` Edge Function.
nonisolated struct CreateOrderRequestDTO: Encodable, Sendable {
  let shippingAddress: AddressDTO?
  let idempotencyKey: String
}

/// Body of `checkout/orders/:id/confirm-payment`.
nonisolated struct ConfirmPaymentRequestDTO: Encodable, Sendable {
  let providerReference: String?
}

/// Body of `rpc/my_order`.
nonisolated struct OrderIdParamsDTO: Encodable, Sendable {
  let pOrderId: String

  enum CodingKeys: String, CodingKey {
    case pOrderId = "p_order_id"
  }
}

/// Body of `rpc/seller_orders` (the RPC owns its opaque cursor).
nonisolated struct SellerOrdersParamsDTO: Encodable, Sendable {
  let pStatus: String?
  let pLimit: Int
  let pCursor: String?

  enum CodingKeys: String, CodingKey {
    case pStatus = "p_status"
    case pLimit = "p_limit"
    case pCursor = "p_cursor"
  }
}

/// Body of `rpc/seller_update_order`.
nonisolated struct SellerUpdateOrderParamsDTO: Encodable, Sendable {
  let pOrderId: String
  let pStatus: String
  let pTrackingNumber: String?

  enum CodingKeys: String, CodingKey {
    case pOrderId = "p_order_id"
    case pStatus = "p_status"
    case pTrackingNumber = "p_tracking_number"
  }
}

// MARK: - Entitlements

/// Response items of the `apple-entitlements` Edge Function.
nonisolated struct EntitlementDTO: Codable, Sendable {
  let productId: String
  let appStoreProductId: String
  let originalTransactionId: String
  let purchasedAt: Date
  let expiresAt: Date?
}

/// Body of the `apple-entitlements` Edge Function.
nonisolated struct AppleTransactionRequestDTO: Encodable, Sendable {
  let signedTransaction: String
}
