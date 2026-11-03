import Fluent
import SQLKit

struct CreateAuthIdentities: AsyncMigration {
    var name: String { "2026_11_03_0200_CreateAuthIdentities" }

    func prepare(on database: any Database) async throws {
        let provider = try await database.enum("identity_provider")
            .case(IdentityProvider.apple.rawValue)
            .case(IdentityProvider.google.rawValue)
            .create()

        try await database.schema(AuthIdentity.schema)
            .id()
            .field("user_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("provider", provider, .required)
            .field("provider_subject", .string, .required)
            .field("email", .string)
            .field("created_at", .datetime, .required)
            .unique(on: "provider", "provider_subject", name: "auth_identities_provider_subject_key")
            .create()

        try await database.execute([
            "CREATE INDEX auth_identities_user_id_idx ON auth_identities (user_id)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(AuthIdentity.schema).delete()
        try await database.enum("identity_provider").delete()
    }
}

struct CreateRefreshTokens: AsyncMigration {
    var name: String { "2026_11_03_0210_CreateRefreshTokens" }

    func prepare(on database: any Database) async throws {
        try await database.schema(RefreshToken.schema)
            .id()
            .field("user_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("token_hash", .string, .required)
            .field("family_id", .uuid, .required)
            .field("expires_at", .datetime, .required)
            .field("revoked_at", .datetime)
            .field("created_at", .datetime, .required)
            .unique(on: "token_hash", name: "refresh_tokens_token_hash_key")
            .create()

        try await database.execute([
            "CREATE INDEX refresh_tokens_user_id_idx ON refresh_tokens (user_id)",
            "CREATE INDEX refresh_tokens_family_id_idx ON refresh_tokens (family_id)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RefreshToken.schema).delete()
    }
}
