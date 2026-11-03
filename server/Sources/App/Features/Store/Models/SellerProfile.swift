import Fluent
import Vapor

/// A Business user's storefront. One per user (`user_id` is unique).
final class SellerProfile: Model, @unchecked Sendable {
    static let schema = "seller_profiles"

    @ID(key: .id) var id: UUID?
    @Parent(key: "user_id") var user: User
    @Field(key: "store_name") var storeName: String
    @Field(key: "bio") var bio: String
    @OptionalField(key: "logo_url") var logoURL: String?
    @OptionalField(key: "cover_url") var coverURL: String?
    @Field(key: "city") var city: String
    @Field(key: "rating") var rating: Double
    @Field(key: "review_count") var reviewCount: Int
    /// Set by Dalil staff only (seed / admin); never writable through the API.
    @Field(key: "is_verified") var isVerified: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(userID: UUID, storeName: String, bio: String, logoURL: String?, coverURL: String?, city: String) {
        self.$user.id = userID
        self.storeName = storeName
        self.bio = bio
        self.logoURL = logoURL
        self.coverURL = coverURL
        self.city = city
        self.rating = 0
        self.reviewCount = 0
        self.isVerified = false
    }
}
