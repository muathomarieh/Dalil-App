import Fluent
import JWT
import Vapor

/// Account creation and sign-in. Every successful path ends in `makeResponse`.
struct AuthService: Sendable {
    let req: Request

    func register(_ body: RegisterRequest) async throws -> AuthResponse {
        let email = try body.normalizedEmail()
        if try await User.find(email: email, on: req.db) != nil {
            throw APIError.conflict("An account with this email already exists.")
        }
        let hash = try await req.password.async.hash(body.password)
        let user = User(
            email: email,
            passwordHash: hash,
            userType: body.userType,
            displayName: body.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        try await user.create(on: req.db)
        return try await makeResponse(for: user)
    }

    func login(_ body: LoginRequest) async throws -> AuthResponse {
        let invalid = APIError.unauthorized("Invalid email or password.")
        guard let user = try await User.find(email: body.email, on: req.db),
              let hash = user.passwordHash
        else {
            // Spend comparable time so response latency does not reveal which emails exist.
            _ = try? await req.password.async.hash(body.password)
            throw invalid
        }
        guard try await req.password.async.verify(body.password, created: hash) else {
            throw invalid
        }
        return try await makeResponse(for: user)
    }

    /// Apple / Google sign-in. Resolution order: existing identity → user with the same
    /// *verified* email (identity gets linked) → new user.
    ///
    /// Linking to an email/password account whose email was never verified means the provider has
    /// just proven who owns the address, and it was not necessarily whoever registered it
    /// (pre-account hijacking). In the same transaction the identity is linked, the email marked
    /// verified, the password removed and every refresh-token family of that user revoked, so the
    /// registrant's password and sessions stop working.
    func socialSignIn(
        provider: IdentityProvider,
        token: String,
        displayName: String?,
        userType: UserType?
    ) async throws -> AuthResponse {
        let identity = try await req.application.identityVerifier.verify(token, provider: provider, on: req)
        let email = identity.email.map(User.normalize(email:))

        let user: User = try await req.db.transaction { db in
            if let linked = try await AuthIdentity.query(on: db)
                .filter(\.$provider == provider)
                .filter(\.$providerSubject == identity.subject)
                .with(\.$user)
                .first() {
                let user = linked.user
                if identity.emailVerified, let email, email == user.email, user.emailVerifiedAt == nil {
                    user.emailVerifiedAt = Date()
                    try await user.save(on: db)
                }
                return user
            }

            guard let email, !email.isEmpty else {
                throw APIError.badRequest("The \(provider.rawValue) account did not share an email address.")
            }

            let user: User
            if let existing = try await User.find(email: email, on: db) {
                guard identity.emailVerified else {
                    throw APIError.conflict("An account with this email already exists; sign in with your password to link it.")
                }
                if existing.emailVerifiedAt == nil {
                    // The provider proves ownership; whoever registered the address may not own it.
                    existing.emailVerifiedAt = Date()
                    existing.passwordHash = nil
                    try await existing.save(on: db)
                    try await req.refreshTokens.revokeAll(userID: try existing.requireID(), on: db)
                }
                user = existing
            } else {
                let fallbackName = identity.name ?? String(email.prefix { $0 != "@" })
                let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? fallbackName
                user = User(email: email, passwordHash: nil, userType: userType ?? .traveler, displayName: String(name.prefix(50)))
                user.emailVerifiedAt = identity.emailVerified ? Date() : nil
                try await user.create(on: db)
            }

            try await AuthIdentity(
                userID: try user.requireID(),
                provider: provider,
                providerSubject: identity.subject,
                email: email
            ).create(on: db)
            return user
        }
        return try await makeResponse(for: user)
    }

    func refresh(_ raw: String) async throws -> AuthResponse {
        let rotated = try await req.refreshTokens.rotate(raw)
        guard let user = try await User.find(rotated.userID, on: req.db) else {
            throw APIError.unauthorized("Account no longer exists.")
        }
        return try await makeResponse(for: user, refreshToken: rotated.token)
    }

    private func makeResponse(for user: User, refreshToken: String? = nil) async throws -> AuthResponse {
        let userID = try user.requireID()
        let ttl = req.config.accessTokenTTL
        let payload = AccessTokenPayload(userID: userID, role: user.role, issuedAt: Date(), ttl: ttl)
        let accessToken = try await req.jwt.sign(payload)
        let refresh: String
        if let refreshToken {
            refresh = refreshToken
        } else {
            refresh = try await req.refreshTokens.issue(userID: userID)
        }
        return AuthResponse(accessToken: accessToken, refreshToken: refresh, expiresIn: Int(ttl), user: try UserDTO(user))
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
