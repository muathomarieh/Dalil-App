import Fluent
import SQLKit

struct CreateUsers: AsyncMigration {
    var name: String { "2026_11_03_0100_CreateUsers" }

    func prepare(on database: any Database) async throws {
        let userType = try await database.enum("user_type")
            .case(UserType.traveler.rawValue)
            .case(UserType.business.rawValue)
            .create()
        let role = try await database.enum("user_role")
            .case(UserRole.traveler.rawValue)
            .case(UserRole.business.rawValue)
            .case(UserRole.admin.rawValue)
            .create()

        try await database.schema(User.schema)
            .id()
            .field("email", .string, .required)
            .field("password_hash", .string)
            .field("user_type", userType, .required)
            .field("role", role, .required)
            .field("display_name", .string, .required)
            .field("bio", .string, .required, .sql(.default("")))
            .field("avatar_url", .string)
            .field("settings", .dictionary, .required)
            .field("level", .int, .required, .sql(.default(1)))
            .field("current_xp", .int, .required, .sql(.default(0)))
            .field("current_title", .string, .required)
            .field("stamps_collected", .int, .required, .sql(.default(0)))
            .field("places_visited", .int, .required, .sql(.default(0)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "email", name: "users_email_key")
            .constraint(.sql(embed: "CONSTRAINT \(ident: "users_email_lowercase") CHECK (email = lower(email))"))
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(User.schema).delete()
        try await database.enum("user_role").delete()
        try await database.enum("user_type").delete()
    }
}
