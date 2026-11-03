import Fluent
import SQLKit

struct CreateAchievements: AsyncMigration {
    var name: String { "2026_11_03_0400_CreateAchievements" }

    func prepare(on database: any Database) async throws {
        var builder = database.enum("achievement_rarity")
        for rarity in AchievementRarity.allCases { builder = builder.case(rarity.rawValue) }
        let rarity = try await builder.create()

        try await database.schema(Achievement.schema)
            .id()
            .field("slug", .string, .required)
            .field("title", .string, .required)
            .field("description", .string, .required)
            .field("image_url", .string, .required)
            .field("rarity", rarity, .required)
            .field("xp_reward", .int, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "slug", name: "achievements_slug_key")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Achievement.schema).delete()
        try await database.enum("achievement_rarity").delete()
    }
}

struct CreateUserAchievements: AsyncMigration {
    var name: String { "2026_11_03_0410_CreateUserAchievements" }

    func prepare(on database: any Database) async throws {
        try await database.schema(UserAchievements.table)
            .field("user_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("achievement_id", .uuid, .required, .references(Achievement.schema, "id", onDelete: .cascade))
            .field("earned_at", .datetime, .required)
            .compositeIdentifier(over: "user_id", "achievement_id")
            .create()

        // The PK covers lookups by user_id; index the other FK.
        try await database.execute([
            "CREATE INDEX user_achievements_achievement_id_idx ON user_achievements (achievement_id)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(UserAchievements.table).delete()
    }
}
