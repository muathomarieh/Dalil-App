//
//  StoreRowDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation

// snake_case rows of the Store tables (`supabase/migrations/2026112000101*`–`109*`), read and written
// through PostgREST. Computed fields (`is_owned`, `product_count`, `refund_pending_minor`) are
// selected by name.

// MARK: - Catalog

nonisolated struct SellerSummaryRowDTO: Codable, Sendable {
  static let columns = "id,store_name,logo_url,is_verified"

  let id: String
  let storeName: String
  let logoUrl: String?
  let isVerified: Bool

  enum CodingKeys: String, CodingKey {
    case id
    case storeName = "store_name"
    case logoUrl = "logo_url"
    case isVerified = "is_verified"
  }
}

nonisolated struct ProductRowDTO: Codable, Sendable {
  static let baseColumns = "id,kind,category,title,description,price_minor,currency,image_urls,stock,app_store_product_id,place_id,city,rating,review_count,is_active,popularity,created_at,updated_at"
  /// Catalog reads: the caller's `is_owned` and the seller summary.
  static let columns = "\(baseColumns),is_owned,seller:seller_profiles(\(SellerSummaryRowDTO.columns))"
  /// Seller hub: only products of the caller's storefront (`seller.user_id = auth.uid()`).
  static let ownedColumns = "\(baseColumns),is_owned,seller:seller_profiles!inner(\(SellerSummaryRowDTO.columns),user_id)"

  let id: String
  let kind: String
  let category: String
  let title: String
  let description: String
  let priceMinor: Int
  let currency: String
  let imageUrls: [String]
  let stock: Int?
  let appStoreProductId: String?
  let placeId: String?
  let city: String?
  let rating: Double
  let reviewCount: Int
  let isActive: Bool
  /// `rating × review_count`, the `rating` sort key.
  let popularity: Decimal
  let createdAt: String
  let updatedAt: String
  /// Computed field; absent where not selected (cart lines).
  let isOwned: Bool?
  let seller: SellerSummaryRowDTO?

  enum CodingKeys: String, CodingKey {
    case id, kind, category, title, description, currency, stock, city, rating, popularity, seller
    case priceMinor = "price_minor"
    case imageUrls = "image_urls"
    case appStoreProductId = "app_store_product_id"
    case placeId = "place_id"
    case reviewCount = "review_count"
    case isActive = "is_active"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case isOwned = "is_owned"
  }
}

nonisolated struct SellerProfileRowDTO: Codable, Sendable {
  static let columns = "id,user_id,store_name,bio,logo_url,cover_url,city,rating,review_count,is_verified,product_count,created_at"

  let id: String
  let userId: String
  let storeName: String
  let bio: String
  let logoUrl: String?
  let coverUrl: String?
  let city: String
  let rating: Double
  let reviewCount: Int
  let isVerified: Bool
  let productCount: Int
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id, bio, city, rating
    case userId = "user_id"
    case storeName = "store_name"
    case logoUrl = "logo_url"
    case coverUrl = "cover_url"
    case reviewCount = "review_count"
    case isVerified = "is_verified"
    case productCount = "product_count"
    case createdAt = "created_at"
  }
}

// MARK: - Seller Writes

/// Upsert of `seller_profiles` (`on_conflict=user_id`; `user_id` defaults to `auth.uid()`).
nonisolated struct SellerProfileUpsertRowDTO: Encodable, Sendable {
  let storeName: String
  let bio: String
  let logoUrl: String?
  let coverUrl: String?
  let city: String

  enum CodingKeys: String, CodingKey {
    case bio, city
    case storeName = "store_name"
    case logoUrl = "logo_url"
    case coverUrl = "cover_url"
  }
}

/// `INSERT products` by a seller (rating, review count and App Store id are Dalil-owned).
nonisolated struct ProductInsertRowDTO: Encodable, Sendable {
  let sellerId: String
  let kind: String
  let category: String
  let title: String
  let description: String
  let priceMinor: Int
  let currency: String
  let imageUrls: [String]
  let stock: Int?
  let placeId: String?
  let city: String?

  enum CodingKeys: String, CodingKey {
    case kind, category, title, description, currency, stock, city
    case sellerId = "seller_id"
    case priceMinor = "price_minor"
    case imageUrls = "image_urls"
    case placeId = "place_id"
  }
}

/// `PATCH products`; `nil` fields are omitted (unchanged).
nonisolated struct ProductUpdateRowDTO: Encodable, Sendable {
  let kind: String?
  let category: String?
  let title: String?
  let description: String?
  let priceMinor: Int?
  let currency: String?
  let imageUrls: [String]?
  let stock: Int?
  let placeId: String?
  let city: String?
  let isActive: Bool?

  enum CodingKeys: String, CodingKey {
    case kind, category, title, description, currency, stock, city
    case priceMinor = "price_minor"
    case imageUrls = "image_urls"
    case placeId = "place_id"
    case isActive = "is_active"
  }
}

// MARK: - Cart

nonisolated struct CartItemRowDTO: Codable, Sendable {
  static let columns = "quantity,created_at,product:products(\(ProductRowDTO.baseColumns),seller:seller_profiles(\(SellerSummaryRowDTO.columns)))"

  let quantity: Int
  let createdAt: String
  let product: ProductRowDTO

  enum CodingKeys: String, CodingKey {
    case quantity, product
    case createdAt = "created_at"
  }
}

/// Upsert of one cart line (`on_conflict=user_id,product_id`; `user_id` defaults to `auth.uid()`).
nonisolated struct CartItemUpsertRowDTO: Encodable, Sendable {
  let productId: String
  let quantity: Int

  enum CodingKeys: String, CodingKey {
    case quantity
    case productId = "product_id"
  }
}

// MARK: - Orders

nonisolated struct OrderItemRowDTO: Codable, Sendable {
  static let columns = "product_id,title,image_url,unit_price_minor,quantity,seller_id"

  let productId: String?
  let title: String
  let imageUrl: String?
  let unitPriceMinor: Int
  let quantity: Int
  let sellerId: String?

  enum CodingKeys: String, CodingKey {
    case title, quantity
    case productId = "product_id"
    case imageUrl = "image_url"
    case unitPriceMinor = "unit_price_minor"
    case sellerId = "seller_id"
  }
}

/// `orders` row for the buyer's order list, with its lines and the computed refund.
nonisolated struct OrderRowDTO: Codable, Sendable {
  static let columns = "id,status,subtotal_minor,shipping_minor,total_minor,currency,shipping_address,refund_pending_minor,created_at,updated_at,order_items(\(OrderItemRowDTO.columns))"

  let id: String
  let status: String
  let subtotalMinor: Int
  let shippingMinor: Int
  let totalMinor: Int
  let currency: String
  /// jsonb in API `Address` shape (camelCase keys).
  let shippingAddress: AddressDTO?
  let refundPendingMinor: Int
  let createdAt: String
  let updatedAt: String
  let orderItems: [OrderItemRowDTO]

  enum CodingKeys: String, CodingKey {
    case id, status, currency
    case subtotalMinor = "subtotal_minor"
    case shippingMinor = "shipping_minor"
    case totalMinor = "total_minor"
    case shippingAddress = "shipping_address"
    case refundPendingMinor = "refund_pending_minor"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case orderItems = "order_items"
  }
}

// MARK: - Entitlements

/// Row of the `active_entitlements` view (`GET /me/entitlements`).
nonisolated struct EntitlementRowDTO: Codable, Sendable {
  static let columns = "product_id,app_store_product_id,original_transaction_id,purchased_at,expires_at"

  let productId: String
  let appStoreProductId: String
  let originalTransactionId: String
  let purchasedAt: String
  let expiresAt: String?

  enum CodingKeys: String, CodingKey {
    case productId = "product_id"
    case appStoreProductId = "app_store_product_id"
    case originalTransactionId = "original_transaction_id"
    case purchasedAt = "purchased_at"
    case expiresAt = "expires_at"
  }
}
