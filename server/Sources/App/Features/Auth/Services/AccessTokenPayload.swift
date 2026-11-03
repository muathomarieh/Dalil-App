import JWT
import Vapor

/// Claims of the HS256 access token (API.md §1).
struct AccessTokenPayload: JWTPayload {
    static let type = "access"

    let sub: SubjectClaim
    let exp: ExpirationClaim
    let iat: IssuedAtClaim
    let typ: String
    let role: UserRole

    init(userID: UUID, role: UserRole, issuedAt: Date, ttl: TimeInterval) {
        self.sub = SubjectClaim(value: userID.uuidString.lowercased())
        self.exp = ExpirationClaim(value: issuedAt.addingTimeInterval(ttl))
        self.iat = IssuedAtClaim(value: issuedAt)
        self.typ = Self.type
        self.role = role
    }

    func verify(using algorithm: some JWTAlgorithm) async throws {
        try exp.verifyNotExpired()
        guard typ == Self.type else {
            throw APIError.unauthorized("Wrong token type.")
        }
    }

    var userID: UUID? { UUID(uuidString: sub.value) }
}
