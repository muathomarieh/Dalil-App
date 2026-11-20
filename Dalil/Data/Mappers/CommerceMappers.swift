//
//  CommerceMappers.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// DTO ⇄ Model for docs/API.md §7. Unknown enum values fall back safely so one new value never breaks
// a whole page. Image strings go through `StorageMedia` (bucket `product-images`).

// MARK: - Catalog

nonisolated extension SellerSummaryRowDTO {
  func toDomain(media: StorageMedia) -> SellerSummary {
    SellerSummary(id: id, storeName: storeName, logoURL: media.displayURL(for: logoUrl, in: .productImages), isVerified: isVerified)
  }
}

nonisolated extension SellerProfileRowDTO {
  func toDomain(media: StorageMedia) throws -> SellerProfile {
    SellerProfile(
      id: id, userId: userId, storeName: storeName, bio: bio,
      logoURL: media.displayURL(for: logoUrl, in: .productImages),
      coverURL: media.displayURL(for: coverUrl, in: .productImages),
      city: city, rating: rating, reviewCount: reviewCount, isVerified: isVerified,
      productCount: productCount, createdAt: try PostgresTimestamp.require(createdAt)
    )
  }
}

nonisolated extension ProductRowDTO {
  func toDomain(media: StorageMedia) throws -> Product {
    let category = ProductCategory(rawValue: category)
    /// An unknown kind is treated as digital only when it carries an App Store id — never let it into the cart by accident.
    let fallbackKind: ProductKind = appStoreProductId != nil ? .digital : (category?.kind ?? .physical)
    return Product(
      id: id,
      kind: ProductKind(rawValue: kind) ?? fallbackKind,
      category: category ?? .souvenirs,
      title: title,
      description: description,
      priceMinor: priceMinor,
      currency: currency,
      imageURLs: media.displayURLs(for: imageUrls, in: .productImages),
      seller: seller?.toDomain(media: media),
      stock: stock,
      appStoreProductId: appStoreProductId,
      placeId: placeId,
      city: city,
      rating: rating,
      reviewCount: reviewCount,
      isActive: isActive,
      isOwned: isOwned ?? false,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt)
    )
  }

  /// Keyset of this row for a browse `sort` (always `id` as the tie-breaker).
  func cursor(sort: ProductSort) -> ProductsCursor {
    let value: String
    switch sort {
    case .newest: value = PostgresTimestamp.normalized(createdAt)
    case .priceAsc, .priceDesc: value = String(priceMinor)
    case .rating: value = "\(popularity)"
    }
    return ProductsCursor(sort: sort.rawValue, value: value, id: id)
  }
}

nonisolated extension StoreConfigDTO {
  func toDomain() -> StoreConfig {
    StoreConfig(checkoutEnabled: checkoutEnabled, currencies: currencies)
  }
}

// MARK: - Seller Writes

nonisolated extension SellerProfileUpsertRowDTO {
  init(_ draft: SellerProfileDraft, media: StorageMedia) {
    self.init(
      storeName: draft.storeName,
      bio: draft.bio,
      logoUrl: draft.logoURL.map { media.storedValue(for: $0, in: .productImages) },
      coverUrl: draft.coverURL.map { media.storedValue(for: $0, in: .productImages) },
      city: draft.city
    )
  }
}

nonisolated extension ProductInsertRowDTO {
  init(_ draft: ProductDraft, sellerId: String, media: StorageMedia) {
    self.init(
      sellerId: sellerId,
      kind: draft.kind.rawValue,
      category: draft.category.rawValue,
      title: draft.title,
      description: draft.description,
      priceMinor: draft.priceMinor,
      currency: draft.currency,
      imageUrls: media.storedValues(for: draft.imageURLs, in: .productImages),
      stock: draft.stock,
      placeId: draft.placeId,
      city: draft.city
    )
  }
}

nonisolated extension ProductUpdateRowDTO {
  init(_ update: ProductUpdate, media: StorageMedia) {
    self.init(
      kind: update.kind?.rawValue,
      category: update.category?.rawValue,
      title: update.title,
      description: update.description,
      priceMinor: update.priceMinor,
      currency: update.currency,
      imageUrls: update.imageURLs.map { media.storedValues(for: $0, in: .productImages) },
      stock: update.stock,
      placeId: update.placeId,
      city: update.city,
      isActive: update.isActive
    )
  }
}

nonisolated extension SellerStatsDTO {
  func toDomain() -> SellerStats {
    SellerStats(
      activeProducts: activeProducts,
      inactiveProducts: inactiveProducts,
      openOrders: openOrders,
      revenueThisMonth: Money(minorUnits: revenueThisMonthMinor, currency: currency)
    )
  }
}

// MARK: - Cart

nonisolated extension Array where Element == CartItemRowDTO {
  /// Totals are summed from the lines (display only; checkout re-prices everything in SQL).
  func toCart(media: StorageMedia) throws -> Cart {
    let items = try map { CartItem(product: try $0.product.toDomain(media: media), quantity: $0.quantity) }
    return Cart(items: items, currency: items.first?.product.currency ?? Money.defaultCurrency)
  }
}

// MARK: - Orders

nonisolated extension AddressDTO {
  init(_ address: Address) {
    self.init(
      fullName: address.fullName, phone: address.phone, line1: address.line1, line2: address.line2,
      city: address.city, country: address.country, postalCode: address.postalCode
    )
  }

  func toDomain() -> Address {
    Address(fullName: fullName, phone: phone, line1: line1, line2: line2, city: city, country: country, postalCode: postalCode)
  }
}

nonisolated extension OrderItemDTO {
  func toDomain(media: StorageMedia) -> OrderItem {
    OrderItem(
      productId: productId, title: title, imageURL: media.displayURL(for: imageURL, in: .productImages),
      unitPriceMinor: unitPriceMinor, quantity: quantity, sellerId: sellerId
    )
  }
}

nonisolated extension OrderItemRowDTO {
  func toDomain(media: StorageMedia) -> OrderItem {
    OrderItem(
      productId: productId, title: title, imageURL: media.displayURL(for: imageUrl, in: .productImages),
      unitPriceMinor: unitPriceMinor, quantity: quantity, sellerId: sellerId
    )
  }
}

nonisolated extension OrderDTO {
  func toDomain(media: StorageMedia) -> Order {
    Order(
      id: id,
      items: items.map { $0.toDomain(media: media) },
      subtotalMinor: subtotalMinor,
      shippingMinor: shippingMinor,
      totalMinor: totalMinor,
      currency: currency,
      status: OrderStatus(rawValue: status) ?? .pendingPayment,
      shippingAddress: shippingAddress?.toDomain(),
      refundPendingMinor: refundPendingMinor,
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

nonisolated extension OrderRowDTO {
  func toDomain(media: StorageMedia) throws -> Order {
    Order(
      id: id,
      items: orderItems.map { $0.toDomain(media: media) },
      subtotalMinor: subtotalMinor,
      shippingMinor: shippingMinor,
      totalMinor: totalMinor,
      currency: currency,
      status: OrderStatus(rawValue: status) ?? .pendingPayment,
      shippingAddress: shippingAddress?.toDomain(),
      refundPendingMinor: refundPendingMinor,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt)
    )
  }

  var cursor: CreatedAtCursor { CreatedAtCursor(createdAt: createdAt, id: id) }
}

nonisolated extension PaymentDTO {
  func toDomain() -> Payment {
    Payment(provider: provider, status: PaymentStatus(rawValue: status) ?? .failed, clientSecret: clientSecret, redirectURL: redirectURL)
  }
}

nonisolated extension CheckoutResponseDTO {
  func toDomain(media: StorageMedia) -> CheckoutResult {
    CheckoutResult(order: order.toDomain(media: media), payment: payment.toDomain())
  }
}

nonisolated extension SellerOrderDTO {
  func toDomain(media: StorageMedia) -> SellerOrder {
    SellerOrder(
      id: id,
      orderId: orderId,
      buyer: buyer.map {
        UserSummary(id: $0.id, displayName: $0.displayName, avatarURL: media.displayURL(for: $0.avatarPath, in: .avatars), level: $0.level)
      },
      items: items.map { $0.toDomain(media: media) },
      subtotalMinor: subtotalMinor,
      currency: currency,
      status: OrderStatus(rawValue: status) ?? .pendingPayment,
      refundStatus: RefundStatus(rawValue: refundStatus) ?? .none,
      shippingAddress: shippingAddress?.toDomain(),
      trackingNumber: trackingNumber,
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

// MARK: - Entitlements

nonisolated extension EntitlementDTO {
  func toDomain() -> Entitlement {
    Entitlement(
      productId: productId, appStoreProductId: appStoreProductId, originalTransactionId: originalTransactionId,
      purchasedAt: purchasedAt, expiresAt: expiresAt
    )
  }
}

nonisolated extension EntitlementRowDTO {
  func toDomain() throws -> Entitlement {
    Entitlement(
      productId: productId, appStoreProductId: appStoreProductId, originalTransactionId: originalTransactionId,
      purchasedAt: try PostgresTimestamp.require(purchasedAt),
      expiresAt: try expiresAt.map(PostgresTimestamp.require)
    )
  }
}
