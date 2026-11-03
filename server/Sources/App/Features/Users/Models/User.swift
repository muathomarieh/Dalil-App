import Fluent
import Vapor

/// API.md §2 `UserType`. Raw values are the contract's capitalised strings.
enum UserType: String, Codable, CaseIterable, Sendable {
    case traveler = "Traveler"
    case business = "Business"
}

/// Authorization role carried in the access token. `admin` is assigned manually, never via the API.
enum UserRole: String, Codable, CaseIterable, Sendable {
    case traveler
    case business
    case admin

    init(userType: UserType) {
        switch userType {
        case .traveler: self = .traveler
        case .business: self = .business
        }
    }
}

struct UserSettings: Codable, Sendable, Equatable {
    var notificationsEnabled: Bool
    var emailNotifications: Bool
    var pushNotifications: Bool
    var locationSharing: Bool
    var language: String
    var isDarkTheme: Bool

    static let `default` = UserSettings(
        notificationsEnabled: true,
        emailNotifications: true,
        pushNotifications: true,
        locationSharing: true,
        language: "en",
        isDarkTheme: true
    )
}

final class User: Model, @unchecked Sendable {
    static let schema = "users"

    @ID(key: .id) var id: UUID?
    /// Always stored lower-cased (enforced by a CHECK constraint).
    @Field(key: "email") var email: String
    /// `nil` for accounts that only sign in with Apple/Google.
    @OptionalField(key: "password_hash") var passwordHash: String?
    /// When Apple / Google last vouched for `email`. `nil` for email/password registrations, whose
    /// address is unproven (link-based verification is a TODO, see API.md §1).
    @OptionalField(key: "email_verified_at") var emailVerifiedAt: Date?
    @Enum(key: "user_type") var userType: UserType
    @Enum(key: "role") var role: UserRole
    @Field(key: "display_name") var displayName: String
    @Field(key: "bio") var bio: String
    @OptionalField(key: "avatar_url") var avatarURL: String?
    @Field(key: "settings") var settings: UserSettings

    @Field(key: "level") var level: Int
    @Field(key: "current_xp") var currentXP: Int
    @Field(key: "current_title") var currentTitle: String
    @Field(key: "stamps_collected") var stampsCollected: Int
    @Field(key: "places_visited") var placesVisited: Int

    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(email: String, passwordHash: String?, userType: UserType, displayName: String) {
        self.email = User.normalize(email: email)
        self.passwordHash = passwordHash
        self.userType = userType
        self.role = UserRole(userType: userType)
        self.displayName = displayName
        self.bio = ""
        self.avatarURL = nil
        self.settings = .default
        self.level = 1
        self.currentXP = 0
        self.currentTitle = "Beginner Explorer"
        self.stampsCollected = 0
        self.placesVisited = 0
    }

    static func normalize(email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

extension User {
    static func find(email: String, on db: any Database) async throws -> User? {
        try await User.query(on: db).filter(\.$email == normalize(email: email)).first()
    }
}
