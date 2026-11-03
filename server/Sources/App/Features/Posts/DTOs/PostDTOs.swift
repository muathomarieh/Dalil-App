import Vapor

/// API.md §4 `Post`.
struct PostDTO: Content {
    let id: String
    let author: UserSummaryDTO
    let title: String?
    let text: String
    let hashtags: [String]
    let category: PostCategory
    let placeId: String?
    let placeName: String?
    let location: String?
    let imageURLs: [String]
    let likesCount: Int
    let likedByMe: Bool
    let createdAt: Date
    let updatedAt: Date

    /// `post.author` and `post.place` must be eager-loaded.
    init(_ post: Post, likedByMe: Bool) throws {
        let createdAt = post.createdAt ?? Date()
        self.id = try post.requireID().wire
        self.author = try UserSummaryDTO(post.author)
        self.title = post.title
        self.text = post.text
        self.hashtags = post.hashtags
        self.category = post.category
        self.placeId = post.$place.id?.wire
        self.placeName = post.place?.name
        self.location = post.location
        self.imageURLs = post.imageURLs
        self.likesCount = post.likesCount
        self.likedByMe = likedByMe
        self.createdAt = createdAt
        self.updatedAt = post.updatedAt ?? createdAt
    }
}

enum PostLimits {
    static let maxText = 500
    static let maxImages = 4
    static let maxTitle = 120
    static let maxHashtags = 10
    static let maxHashtagLength = 50
    static let maxLocation = 120
}

struct CreatePostRequest: Content, Validatable {
    let title: String?
    let text: String?
    let hashtags: [String]?
    let category: PostCategory
    let placeId: UUID?
    let location: String?
    let imageURLs: [String]?

    static func validations(_ validations: inout Validations) {
        validations.add("title", as: String.self, is: .count(...PostLimits.maxTitle), required: false)
        validations.add("text", as: String.self, is: .count(...PostLimits.maxText), required: false)
        validations.add("hashtags", as: [String].self, is: .count(...PostLimits.maxHashtags), required: false)
        validations.add("category", as: String.self, is: .in(PostCategory.allCases.map(\.rawValue)))
        validations.add("location", as: String.self, is: .count(...PostLimits.maxLocation), required: false)
        validations.add("imageURLs", as: [String].self, is: .count(...PostLimits.maxImages), required: false)
    }
}

struct UpdatePostRequest: Content, Validatable {
    let title: String?
    let text: String?
    let hashtags: [String]?
    let category: PostCategory?
    let location: String?

    static func validations(_ validations: inout Validations) {
        validations.add("title", as: String.self, is: .count(...PostLimits.maxTitle), required: false)
        validations.add("text", as: String.self, is: .count(...PostLimits.maxText), required: false)
        validations.add("hashtags", as: [String].self, is: .count(...PostLimits.maxHashtags), required: false)
        validations.add("category", as: String.self, is: .in(PostCategory.allCases.map(\.rawValue)), required: false)
        validations.add("location", as: String.self, is: .count(...PostLimits.maxLocation), required: false)
    }
}
