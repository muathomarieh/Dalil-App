import Vapor

struct UserStatsDTO: Content {
    let level: Int
    let currentXP: Int
    /// XP needed to reach `level + 1` (`UserLevels.xpRequired`). The app never derives it itself.
    let nextLevelXP: Int
    let currentTitle: String
    let stampsCollected: Int
    let placesVisited: Int
}

/// Levelling rules — the single source of truth (API.md §2 `UserStats.nextLevelXP`).
enum UserLevels {
    /// Total XP a user at `level` needs to reach the next level.
    static func xpRequired(after level: Int) -> Int {
        (max(level, 1) + 1) * 100
    }
}

/// API.md §2 `User`.
struct UserDTO: Content {
    let id: String
    let email: String
    let userType: UserType
    let displayName: String
    let bio: String
    let avatarURL: String?
    let stats: UserStatsDTO
    let settings: UserSettings
    let createdAt: Date
    let updatedAt: Date

    init(_ user: User) throws {
        let createdAt = user.createdAt ?? Date()
        self.id = try user.requireID().wire
        self.email = user.email
        self.userType = user.userType
        self.displayName = user.displayName
        self.bio = user.bio
        self.avatarURL = user.avatarURL
        self.stats = UserStatsDTO(
            level: user.level,
            currentXP: user.currentXP,
            nextLevelXP: UserLevels.xpRequired(after: user.level),
            currentTitle: user.currentTitle,
            stampsCollected: user.stampsCollected,
            placesVisited: user.placesVisited
        )
        self.settings = user.settings
        self.createdAt = createdAt
        self.updatedAt = user.updatedAt ?? createdAt
    }
}

/// API.md §2 `UserSummary`.
struct UserSummaryDTO: Content {
    let id: String
    let displayName: String
    let avatarURL: String?
    let level: Int

    init(_ user: User) throws {
        self.id = try user.requireID().wire
        self.displayName = user.displayName
        self.avatarURL = user.avatarURL
        self.level = user.level
    }
}

/// Every field optional so the client can send a partial settings object.
struct UserSettingsPatch: Codable, Sendable {
    var notificationsEnabled: Bool?
    var emailNotifications: Bool?
    var pushNotifications: Bool?
    var locationSharing: Bool?
    var language: String?
    var isDarkTheme: Bool?

    func applied(to settings: UserSettings) -> UserSettings {
        var result = settings
        if let notificationsEnabled { result.notificationsEnabled = notificationsEnabled }
        if let emailNotifications { result.emailNotifications = emailNotifications }
        if let pushNotifications { result.pushNotifications = pushNotifications }
        if let locationSharing { result.locationSharing = locationSharing }
        if let language { result.language = language }
        if let isDarkTheme { result.isDarkTheme = isDarkTheme }
        return result
    }
}

struct UpdateMeRequest: Content, Validatable {
    var displayName: String?
    var bio: String?
    /// `null` is indistinguishable from absent here; send `""` to remove the avatar.
    var avatarURL: String?
    var settings: UserSettingsPatch?

    static func validations(_ validations: inout Validations) {
        validations.add("displayName", as: String.self, is: .count(1...50), required: false)
        validations.add("bio", as: String.self, is: .count(...300), required: false)
        validations.add("avatarURL", as: String.self, is: .count(...2048), required: false)
    }
}
