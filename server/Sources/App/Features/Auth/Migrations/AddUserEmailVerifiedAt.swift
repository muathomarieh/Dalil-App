import Fluent
import SQLKit

/// `users.email_verified_at`: set when Apple / Google vouch for the address (API.md §1). An account
/// whose email is not verified (email/password registration) can be claimed by the verified owner.
/// Lives in the Auth feature because the backfill reads `auth_identities`.
struct AddUserEmailVerifiedAt: AsyncMigration {
    var name: String { "2026_11_05_0220_AddUserEmailVerifiedAt" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            "ALTER TABLE users ADD COLUMN email_verified_at timestamptz",
            // Identities linked so far were only ever linked by a verified email (or created the user).
            """
            UPDATE users u SET email_verified_at = COALESCE(u.updated_at, u.created_at)
            WHERE EXISTS (SELECT 1 FROM auth_identities i WHERE i.user_id = u.id)
            """,
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute(["ALTER TABLE users DROP COLUMN IF EXISTS email_verified_at"])
    }
}
