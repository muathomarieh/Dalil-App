import Fluent
import Vapor

enum PostCategory: String, Codable, CaseIterable, Sendable {
    case trending, historical, food, culture, adventure, personal
}

final class Post: Model, KeysetPaginatable, @unchecked Sendable {
    static let schema = "posts"

    @ID(key: .id) var id: UUID?
    @Parent(key: "author_id") var author: User
    @OptionalField(key: "title") var title: String?
    @Field(key: "text") var text: String
    @Field(key: "hashtags") var hashtags: [String]
    @Enum(key: "category") var category: PostCategory
    @OptionalParent(key: "place_id") var place: Place?
    @OptionalField(key: "location") var location: String?
    @Field(key: "image_urls") var imageURLs: [String]
    /// Maintained exclusively by the `post_likes_count` trigger; never written by the app.
    @Field(key: "likes_count") var likesCount: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        authorID: UUID, title: String?, text: String, hashtags: [String], category: PostCategory,
        placeID: UUID?, location: String?, imageURLs: [String]
    ) {
        self.$author.id = authorID
        self.title = title
        self.text = text
        self.hashtags = hashtags
        self.category = category
        self.$place.id = placeID
        self.location = location
        self.imageURLs = imageURLs
        self.likesCount = 0
    }
}
