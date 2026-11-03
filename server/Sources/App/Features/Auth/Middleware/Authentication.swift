import Fluent
import JWT
import Vapor

/// The caller identified by a valid access token. Resolved without a database round-trip.
struct AuthPrincipal: Authenticatable, Sendable {
    let userID: UUID
    let role: UserRole
}

/// Optional authentication: anonymous requests pass through, but a *present and invalid*
/// bearer token is rejected with 401 so the client knows to refresh.
struct OptionalAuthentication: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        try await Self.authenticate(request)
        return try await next.respond(to: request)
    }

    static func authenticate(_ request: Request) async throws {
        guard !request.auth.has(AuthPrincipal.self),
              let token = request.headers.bearerAuthorization?.token
        else { return }
        let payload = try await request.jwt.verify(token, as: AccessTokenPayload.self)
        guard let userID = payload.userID else {
            throw APIError.unauthorized("Invalid token subject.")
        }
        request.auth.login(AuthPrincipal(userID: userID, role: payload.role))
    }
}

/// Requires a valid access token (🔒 endpoints).
struct AuthGuard: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        try await OptionalAuthentication.authenticate(request)
        guard request.auth.has(AuthPrincipal.self) else {
            throw APIError.unauthorized()
        }
        return try await next.respond(to: request)
    }
}

extension Request {
    var principal: AuthPrincipal {
        get throws {
            guard let principal = auth.get(AuthPrincipal.self) else { throw APIError.unauthorized() }
            return principal
        }
    }

    /// Loads the authenticated user's row; 401 if the account was deleted after the token was issued.
    func currentUser() async throws -> User {
        guard let user = try await User.find(try principal.userID, on: db) else {
            throw APIError.unauthorized("Account no longer exists.")
        }
        return user
    }
}
