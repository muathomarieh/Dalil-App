import Crypto
import Fluent
import SQLKit
import Vapor

/// Issues, rotates and revokes opaque refresh tokens.
///
/// Rotation is a single conditional `UPDATE … RETURNING`, so two concurrent refreshes with
/// the same token cannot both succeed. Presenting an already-revoked token is treated as
/// theft: the whole family (session) is revoked.
struct RefreshTokenService: Sendable {
    let database: any Database
    let ttl: TimeInterval

    struct Rotated: Sendable {
        let userID: UUID
        let token: String
    }

    func issue(userID: UUID, familyID: UUID = UUID(), on db: (any Database)? = nil) async throws -> String {
        let raw = Self.generate()
        let token = RefreshToken(
            userID: userID,
            tokenHash: Self.hash(raw),
            familyID: familyID,
            expiresAt: Date().addingTimeInterval(ttl)
        )
        try await token.create(on: db ?? database)
        return raw
    }

    func rotate(_ raw: String) async throws -> Rotated {
        let hash = Self.hash(raw)

        let rotated: Rotated? = try await database.transaction { db in
            let consumed = try await db.sql.raw("""
                UPDATE refresh_tokens SET revoked_at = now()
                WHERE token_hash = \(bind: hash) AND revoked_at IS NULL AND expires_at > now()
                RETURNING user_id, family_id
                """).first(decoding: TokenRow.self)
            guard let consumed else { return nil }
            let next = try await issue(userID: consumed.user_id, familyID: consumed.family_id, on: db)
            return Rotated(userID: consumed.user_id, token: next)
        }
        if let rotated { return rotated }

        // Not rotatable: unknown, expired, or revoked (reuse).
        if let existing = try await RefreshToken.query(on: database).filter(\.$tokenHash == hash).first(),
           existing.revokedAt != nil {
            try await revokeFamily(existing.familyID)
            throw APIError.unauthorized("Refresh token reuse detected; session revoked.")
        }
        throw APIError.unauthorized("Invalid or expired refresh token.")
    }

    /// Logs out the session the token belongs to. Unknown tokens are ignored (idempotent).
    func revoke(_ raw: String) async throws {
        guard let token = try await RefreshToken.query(on: database).filter(\.$tokenHash == Self.hash(raw)).first() else {
            return
        }
        try await revokeFamily(token.familyID)
    }

    /// Revokes every session of a user (all families), e.g. when the account changes hands.
    func revokeAll(userID: UUID, on db: (any Database)? = nil) async throws {
        try await (db ?? database).sql.raw("""
            UPDATE refresh_tokens SET revoked_at = now()
            WHERE user_id = \(bind: userID) AND revoked_at IS NULL
            """).run()
    }

    private func revokeFamily(_ familyID: UUID) async throws {
        try await database.sql.raw("""
            UPDATE refresh_tokens SET revoked_at = now()
            WHERE family_id = \(bind: familyID) AND revoked_at IS NULL
            """).run()
    }

    private struct TokenRow: Decodable {
        let user_id: UUID
        let family_id: UUID
    }

    /// 256 bits of CSPRNG output, base64url.
    static func generate() -> String {
        Data([UInt8].random(count: 32)).base64URLEncodedString()
    }

    static func hash(_ raw: String) -> String {
        SHA256.hash(data: Data(raw.utf8)).hexEncoded
    }
}

extension Request {
    var refreshTokens: RefreshTokenService {
        RefreshTokenService(database: db, ttl: config.refreshTokenTTL)
    }
}
