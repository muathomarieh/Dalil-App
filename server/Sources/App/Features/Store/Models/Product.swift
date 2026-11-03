import Fluent
import Vapor

/// A store item. Digital items are Dalil-owned IAP products (`sellerID == nil`,
/// `appStoreProductID != nil`); physical goods and experiences belong to a seller.
/// Both rules are enforced by CHECK constraints (see `CreateProducts`).
///
/// The table also has a generated, GIN-indexed `search_vector` the model does not map.
final class Product: Model, KeysetPaginatable, @unchecked Sendable {
    static let schema = "products"

    @ID(key: .id) var id: UUID?
    @Enum(key: "kind") var kind: ProductKind
    @Enum(key: "category") var category: ProductCategory
    @OptionalField(key: "seller_id") var sellerID: UUID?
    @Field(key: "title") var title: String
    @Field(key: "description") var productDescription: String
    @Field(key: "price_minor") var priceMinor: Int64
    @Field(key: "currency") var currency: String
    @Field(key: "image_urls") var imageURLs: [String]
    /// Physical goods only; `nil` = unlimited.
    @OptionalField(key: "stock") var stock: Int?
    @OptionalField(key: "app_store_product_id") var appStoreProductID: String?
    @OptionalField(key: "place_id") var placeID: UUID?
    @OptionalField(key: "city") var city: String?
    @Field(key: "rating") var rating: Double
    @Field(key: "review_count") var reviewCount: Int
    @Field(key: "is_active") var isActive: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}
