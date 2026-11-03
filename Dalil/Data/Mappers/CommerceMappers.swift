//
//  CommerceMappers.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// DTO ⇄ Model for docs/API.md §7. Unknown enum values fall back safely so one new server value
// never breaks a whole page.

// MARK: - Catalog

nonisolated extension SellerSummaryDTO {
  func toDomain() -> SellerSummary {
    SellerSummary(id: id, storeName: storeName, logoURL: logoURL, isVerified: isVerified)
  }
}

nonisolated extension SellerProfileDTO {
  func toDomain() -> SellerProfile {
    SellerProfile(
      id: id, userId: userId, storeName: storeName, bio: bio, logoURL: logoURL, coverURL: coverURL,
      city: city, rating: rating, reviewCount: reviewCount, isVerified: isVerified,
      productCount: productCount, createdAt: createdAt
    )
  }
}

nonisolated extension ProductDTO {
  func toDomain() -> Product {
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
      imageURLs: imageURLs,
      seller: seller?.toDomain(),
      stock: stock,
      appStoreProductId: appStoreProductId,
      placeId: placeId,
      city: city,
      rating: rating,
      reviewCount: reviewCount,
      isActive: isActive,
      isOwned: isOwned,
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

nonisolated extension StoreConfigDTO {
  func toDomain() -> StoreConfig {
    StoreConfig(checkoutEnabled: checkoutEnabled, currencies: currencies)
  }
}

nonisolated extension StoreHomeDTO {
  func toDomain() -> StoreHome {
    StoreHome(
      featured: featured.map { $0.toDomain() },
      digital: digital.map { $0.toDomain() },
      experiences: experiences.map { $0.toDomain() },
      souvenirs: souvenirs.map { $0.toDomain() },
      topSellers: topSellers.map { $0.toDomain() }
    )
  }
}

// MARK: - Seller Requests

nonisolated extension UpsertSellerRequestDTO {
  init(_ draft: SellerProfileDraft) {
    self.init(storeName: draft.storeName, bio: draft.bio, logoURL: draft.logoURL, coverURL: draft.coverURL, city: draft.city)
  }
}

nonisolated extension CreateProductRequestDTO {
  init(_ draft: ProductDraft) {
    self.init(
      kind: draft.kind.rawValue,
      category: draft.category.rawValue,
      title: draft.title,
      description: draft.description,
      priceMinor: draft.priceMinor,
      currency: draft.currency,
      imageURLs: draft.imageURLs,
      stock: draft.stock,
      placeId: draft.placeId,
      city: draft.city
    )
  }
}

nonisolated extension UpdateProductRequestDTO {
  init(_ update: ProductUpdate) {
    self.init(
      kind: update.kind?.rawValue,
      category: update.category?.rawValue,
      title: update.title,
      description: update.description,
      priceMinor: update.priceMinor,
      currency: update.currency,
      imageURLs: update.imageURLs,
      stock: update.stock,
      placeId: update.placeId,
      city: update.city,
      isActive: update.isActive
    )
  }
}

nonisolated extension UpdateSellerOrderRequestDTO {
  init(_ update: SellerOrderUpdate) {
    self.init(status: update.status.rawValue, trackingNumber: update.trackingNumber)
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

// MARK: - Cart & Orders

nonisolated extension CartDTO {
  func toDomain() -> Cart {
    Cart(
      items: items.map { CartItem(product: $0.product.toDomain(), quantity: $0.quantity) },
      subtotalMinor: subtotalMinor,
      currency: currency,
      itemCount: itemCount
    )
  }
}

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
  func toDomain() -> OrderItem {
    OrderItem(productId: productId, title: title, imageURL: imageURL, unitPriceMinor: unitPriceMinor, quantity: quantity, sellerId: sellerId)
  }
}

nonisolated extension OrderDTO {
  func toDomain() -> Order {
    Order(
      id: id,
      items: items.map { $0.toDomain() },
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

nonisolated extension PaymentDTO {
  func toDomain() -> Payment {
    Payment(provider: provider, status: PaymentStatus(rawValue: status) ?? .failed, clientSecret: clientSecret, redirectURL: redirectURL)
  }
}

nonisolated extension CheckoutResponseDTO {
  func toDomain() -> CheckoutResult {
    CheckoutResult(order: order.toDomain(), payment: payment.toDomain())
  }
}

nonisolated extension SellerOrderDTO {
  func toDomain() -> SellerOrder {
    SellerOrder(
      id: id,
      orderId: orderId,
      buyer: buyer?.toDomain(),
      items: items.map { $0.toDomain() },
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
