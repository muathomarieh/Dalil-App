//
//  Product.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// What is being sold. Digital items are Dalil-only and sold via In-App Purchase (docs/API.md §7.1).
nonisolated enum ProductKind: String, CaseIterable, Identifiable, Hashable, Sendable {
  case physical
  case experience
  case digital

  var id: String { rawValue }

  var title: String {
    switch self {
    case .physical: return String(localized: "Souvenir")
    case .experience: return String(localized: "Experience")
    case .digital: return String(localized: "Digital")
    }
  }

  var pluralTitle: String {
    switch self {
    case .physical: return String(localized: "Souvenirs")
    case .experience: return String(localized: "Experiences")
    case .digital: return String(localized: "Digital")
    }
  }

  var symbolName: String {
    switch self {
    case .physical: return "bag.fill"
    case .experience: return "figure.hiking"
    case .digital: return "sparkles"
    }
  }

  /// Kinds a Business seller may list; `digital` is Dalil-only.
  static let sellerKinds: [ProductKind] = [.physical, .experience]
}

nonisolated enum ProductCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
  case souvenirs, crafts, food, apparel, tours, workshops, arTours, guides, cosmetics, subscription

  var id: String { rawValue }

  var title: String {
    switch self {
    case .souvenirs: return String(localized: "Souvenirs")
    case .crafts: return String(localized: "Crafts")
    case .food: return String(localized: "Food")
    case .apparel: return String(localized: "Apparel")
    case .tours: return String(localized: "Tours")
    case .workshops: return String(localized: "Workshops")
    case .arTours: return String(localized: "AR Tours")
    case .guides: return String(localized: "Guides")
    case .cosmetics: return String(localized: "Cosmetics")
    case .subscription: return String(localized: "Membership")
    }
  }

  var symbolName: String {
    switch self {
    case .souvenirs: return "gift.fill"
    case .crafts: return "paintbrush.pointed.fill"
    case .food: return "fork.knife"
    case .apparel: return "tshirt.fill"
    case .tours: return "map.fill"
    case .workshops: return "hands.and.sparkles.fill"
    case .arTours: return "arkit"
    case .guides: return "book.pages.fill"
    case .cosmetics: return "drop.fill"
    case .subscription: return "crown.fill"
    }
  }

  /// The product kind this category belongs to.
  var kind: ProductKind {
    switch self {
    case .souvenirs, .crafts, .food, .apparel, .cosmetics: return .physical
    case .tours, .workshops: return .experience
    case .arTours, .guides, .subscription: return .digital
    }
  }

  static func categories(for kind: ProductKind) -> [ProductCategory] {
    allCases.filter { $0.kind == kind }
  }
}

/// A store listing (`Product` in docs/API.md §7.1).
nonisolated struct Product: Identifiable, Hashable, Sendable {
  let id: String
  var kind: ProductKind
  var category: ProductCategory
  var title: String
  var description: String
  var priceMinor: Int
  var currency: String
  var imageURLs: [String]
  /// `nil` for digital items (sold by Dalil).
  var seller: SellerSummary?
  /// Physical/experience capacity; `nil` = unlimited.
  var stock: Int?
  /// StoreKit product id, digital only.
  var appStoreProductId: String?
  var placeId: String?
  var city: String?
  var rating: Double
  var reviewCount: Int
  var isActive: Bool
  /// Digital entitlement held by the caller.
  var isOwned: Bool
  let createdAt: Date
  var updatedAt: Date

  // MARK: - Derived
  var price: Money { Money(minorUnits: priceMinor, currency: currency) }
  var isDigital: Bool { kind == .digital }
  /// Physical goods and experiences go through the cart; digital items through In-App Purchase.
  var isCartEligible: Bool { kind != .digital }
  var isSoldOut: Bool { stock == 0 }
  var isSubscription: Bool { category == .subscription }
  var coverImage: String? { imageURLs.first }

  /// Largest quantity a buyer may pick (stock, capped for a sane stepper).
  var maxOrderQuantity: Int {
    min(stock ?? Product.unlimitedQuantityCap, Product.unlimitedQuantityCap)
  }

  /// Show "Only N left" below this stock.
  var isLowStock: Bool {
    guard let stock, kind == .physical else { return false }
    return stock > 0 && stock <= 5
  }

  static let unlimitedQuantityCap = 10
}

/// Sort order for `GET /products`.
nonisolated enum ProductSort: String, CaseIterable, Identifiable, Hashable, Sendable {
  case newest, priceAsc, priceDesc, rating

  var id: String { rawValue }

  var title: String {
    switch self {
    case .newest: return String(localized: "Newest")
    case .priceAsc: return String(localized: "Price: Low to High")
    case .priceDesc: return String(localized: "Price: High to Low")
    case .rating: return String(localized: "Top Rated")
    }
  }
}

/// Filters for `GET /products`; `nil` fields are not sent.
nonisolated struct ProductQuery: Hashable, Sendable {
  var kind: ProductKind?
  var category: ProductCategory?
  var sellerId: String?
  var city: String?
  var text: String?
  var sort: ProductSort = .newest

  static let all = ProductQuery()

  /// Number of user-facing refinements (category / city / non-default sort), for the filter badge.
  var refinementCount: Int {
    [category != nil, city != nil, sort != .newest].filter { $0 }.count
  }
}

/// A new listing created by a Business seller (`POST /me/seller/products`).
nonisolated struct ProductDraft: Hashable, Sendable {
  var kind: ProductKind
  var category: ProductCategory
  var title: String
  var description: String
  var priceMinor: Int
  var currency: String = Money.defaultCurrency
  var imageURLs: [String] = []
  var stock: Int?
  var placeId: String?
  var city: String?

  static let maxImages = 6
  /// Currencies the server accepts for listings.
  static let allowedCurrencies = ["JOD", "USD", "EUR"]
  static let titleLength = 3...80
  static let maxDescriptionLength = 2_000
}

/// Partial update of a listing (`PATCH /me/seller/products/:id`). `nil` leaves a field unchanged.
nonisolated struct ProductUpdate: Hashable, Sendable {
  var kind: ProductKind?
  var category: ProductCategory?
  var title: String?
  var description: String?
  var priceMinor: Int?
  var currency: String?
  var imageURLs: [String]?
  var stock: Int?
  var placeId: String?
  var city: String?
  var isActive: Bool?
}
