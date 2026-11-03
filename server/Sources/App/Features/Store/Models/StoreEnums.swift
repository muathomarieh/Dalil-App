import Foundation

/// API.md §7 `ProductKind`.
enum ProductKind: String, Codable, CaseIterable, Sendable {
    case physical, experience, digital
}

/// API.md §7 `ProductCategory`.
enum ProductCategory: String, Codable, CaseIterable, Sendable {
    case souvenirs, crafts, food, apparel, tours, workshops, arTours, guides, cosmetics, subscription

    /// Categories that only Dalil sells, via In-App Purchase (API.md §7.1).
    static let digitalOnly: Set<ProductCategory> = [.arTours, .guides, .subscription]
}

/// API.md §7.4 `OrderStatus`. Used for both whole orders and per-seller fulfillments.
enum OrderStatus: String, Codable, CaseIterable, Sendable {
    case pendingPayment, paid, shipped, delivered, cancelled, refunded
}
