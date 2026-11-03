//
//  CommerceDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// Wire types for docs/API.md §7 Store. Enum-like fields stay `String` and are mapped with a fallback.

// MARK: - Catalog

nonisolated struct SellerSummaryDTO: Codable, Sendable {
  let id: String
  let storeName: String
  let logoURL: String?
  let isVerified: Bool
}

nonisolated struct SellerProfileDTO: Codable, Sendable {
  let id: String
  let userId: String
  let storeName: String
  let bio: String
  let logoURL: String?
  let coverURL: String?
  let city: String
  let rating: Double
  let reviewCount: Int
  let isVerified: Bool
  let productCount: Int
  let createdAt: Date
}

nonisolated struct ProductDTO: Codable, Sendable {
  let id: String
  let kind: String
  let category: String
  let title: String
  let description: String
  let priceMinor: Int
  let currency: String
  let imageURLs: [String]
  let seller: SellerSummaryDTO?
  let stock: Int?
  let appStoreProductId: String?
  let placeId: String?
  let city: String?
  let rating: Double
  let reviewCount: Int
  let isActive: Bool
  let isOwned: Bool
  let createdAt: Date
  let updatedAt: Date
}

/// Response of `GET /store/config`.
nonisolated struct StoreConfigDTO: Codable, Sendable {
  let checkoutEnabled: Bool
  let paymentProvider: String
  let currencies: [String]
}

nonisolated struct StoreHomeDTO: Codable, Sendable {
  let featured: [ProductDTO]
  let digital: [ProductDTO]
  let experiences: [ProductDTO]
  let souvenirs: [ProductDTO]
  let topSellers: [SellerProfileDTO]
}

// MARK: - Seller Requests

/// Body of `PUT /me/seller`.
nonisolated struct UpsertSellerRequestDTO: Encodable, Sendable {
  let storeName: String
  let bio: String
  let logoURL: String?
  let coverURL: String?
  let city: String
}

/// Body of `POST /me/seller/products`.
nonisolated struct CreateProductRequestDTO: Encodable, Sendable {
  let kind: String
  let category: String
  let title: String
  let description: String
  let priceMinor: Int
  let currency: String
  let imageURLs: [String]
  let stock: Int?
  let placeId: String?
  let city: String?
}

/// Body of `PATCH /me/seller/products/:id`; `nil` fields are omitted.
nonisolated struct UpdateProductRequestDTO: Encodable, Sendable {
  let kind: String?
  let category: String?
  let title: String?
  let description: String?
  let priceMinor: Int?
  let currency: String?
  let imageURLs: [String]?
  let stock: Int?
  let placeId: String?
  let city: String?
  let isActive: Bool?
}

/// Response of `GET /me/seller/stats`.
nonisolated struct SellerStatsDTO: Codable, Sendable {
  let activeProducts: Int
  let inactiveProducts: Int
  let openOrders: Int
  let revenueThisMonthMinor: Int
  let currency: String
}

/// Body of `PATCH /me/seller/orders/:orderId`.
nonisolated struct UpdateSellerOrderRequestDTO: Encodable, Sendable {
  let status: String
  let trackingNumber: String?
}

// MARK: - Cart & Orders

nonisolated struct CartItemDTO: Codable, Sendable {
  let product: ProductDTO
  let quantity: Int
}

nonisolated struct CartDTO: Codable, Sendable {
  let items: [CartItemDTO]
  let subtotalMinor: Int
  let currency: String
  let itemCount: Int
}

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

/// Response of `POST /me/orders`.
nonisolated struct CheckoutResponseDTO: Codable, Sendable {
  let order: OrderDTO
  let payment: PaymentDTO
}

nonisolated struct SellerOrderDTO: Codable, Sendable {
  let id: String
  let orderId: String
  /// Omitted once the buyer deleted their account.
  let buyer: UserSummaryDTO?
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

/// Body of `PUT /me/cart/items/:productId`.
nonisolated struct SetCartQuantityRequestDTO: Encodable, Sendable {
  let quantity: Int
}

/// Body of `POST /me/orders`.
nonisolated struct CreateOrderRequestDTO: Encodable, Sendable {
  let shippingAddress: AddressDTO?
  let idempotencyKey: String
}

/// Body of `POST /me/orders/:id/confirm-payment`.
nonisolated struct ConfirmPaymentRequestDTO: Encodable, Sendable {
  let providerReference: String?
}

// MARK: - Entitlements

nonisolated struct EntitlementDTO: Codable, Sendable {
  let productId: String
  let appStoreProductId: String
  let originalTransactionId: String
  let purchasedAt: Date
  let expiresAt: Date?
}

/// Body of `POST /me/entitlements/apple`.
nonisolated struct AppleTransactionRequestDTO: Encodable, Sendable {
  let signedTransaction: String
}
