import Fluent
import Vapor

enum AchievementRarity: String, Codable, CaseIterable, Sendable {
    case common, rare, epic, legendary
}

final class Achievement: Model, @unchecked Sendable {
    static let schema = "achievements"

    @ID(key: .id) var id: UUID?
    @Field(key: "slug") var slug: String
    @Field(key: "title") var title: String
    @Field(key: "description") var achievementDescription: String
    @Field(key: "image_url") var imageURL: String
    @Enum(key: "rarity") var rarity: AchievementRarity
    @Field(key: "xp_reward") var xpReward: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}

/// Earned achievements live in `user_achievements (user_id, achievement_id, earned_at)` with a
/// composite primary key. It is a pure join table, so it is queried with SQL rather than mapped.
enum UserAchievements {
    static let table = "user_achievements"

    static func achievements(of userID: UUID, on db: any Database) async throws -> [Achievement] {
        try await db.sql.raw("""
            SELECT a.* FROM achievements a
            JOIN user_achievements ua ON ua.achievement_id = a.id
            WHERE ua.user_id = \(bind: userID)
            ORDER BY ua.earned_at DESC, a.id DESC
            """)
            .all()
            .map { try $0.decode(fluentModel: Achievement.self) }
    }

    /// Idempotent grant.
    static func grant(_ achievementID: UUID, to userID: UUID, on db: any Database) async throws {
        try await db.sql.raw("""
            INSERT INTO user_achievements (user_id, achievement_id, earned_at)
            VALUES (\(bind: userID), \(bind: achievementID), now())
            ON CONFLICT DO NOTHING
            """).run()
    }
}
