@testable import App
import Fluent
import JWT
import XCTVapor

final class AuthTests: AppTestCase {
    func testRegisterReturnsTokensAndNormalisedUser() async throws {
        let session = try await register(email: "Alice@Example.COM", displayName: "Alice", userType: "Business")
        XCTAssertEqual(session.auth.user.email, "alice@example.com")
        XCTAssertEqual(session.auth.user.userType, .business)
        XCTAssertEqual(session.auth.expiresIn, 900)
        XCTAssertEqual(session.auth.user.id, session.auth.user.id.lowercased())
        XCTAssertGreaterThanOrEqual(session.auth.refreshToken.count, 43)

        let payload = try await app.jwt.keys.verify(session.token, as: AccessTokenPayload.self)
        XCTAssertEqual(payload.sub.value, session.userID)
        XCTAssertEqual(payload.typ, "access")
        XCTAssertEqual(payload.role, .business)
        XCTAssertEqual(payload.exp.value.timeIntervalSince(payload.iat.value), 900, accuracy: 1)

        // Only the hash of the refresh token is stored.
        let stored = try await RefreshToken.query(on: app.db).all()
        XCTAssertEqual(stored.count, 1)
        XCTAssertNotEqual(stored.first?.tokenHash, session.auth.refreshToken)
        XCTAssertEqual(stored.first?.tokenHash, RefreshTokenService.hash(session.auth.refreshToken))
    }

    func testRegisterRejectsDuplicateEmailCaseInsensitively() async throws {
        try await register(email: "bob@example.com")
        try await app.test(.POST, "v1/auth/register", beforeRequest: { req in
            try req.content.encode(["email": "BOB@example.com", "password": "password123", "displayName": "B", "userType": "Traveler"])
        }, afterResponse: { res async in
            self.assertError(res, .conflict, "conflict")
        })
    }

    func testRegisterValidation() async throws {
        try await app.test(.POST, "v1/auth/register", beforeRequest: { req in
            try req.content.encode(["email": "c@example.com", "password": "short", "displayName": "C", "userType": "Traveler"])
        }, afterResponse: { res async in
            self.assertError(res, .unprocessableEntity, "validation_failed")
        })
        try await app.test(.POST, "v1/auth/register", beforeRequest: { req in
            try req.content.encode(["email": "c@example.com", "password": "password123", "displayName": "C", "userType": "Admin"])
        }, afterResponse: { res async in
            self.assertError(res, .unprocessableEntity, "validation_failed")
        })
    }

    func testLogin() async throws {
        try await register(email: "dana@example.com", password: "correct-horse")
        try await app.test(.POST, "v1/auth/login", beforeRequest: { req in
            try req.content.encode(["email": "Dana@example.com", "password": "correct-horse"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            XCTAssertEqual(try res.content.decode(AuthResponse.self).user.email, "dana@example.com")
        })
        try await app.test(.POST, "v1/auth/login", beforeRequest: { req in
            try req.content.encode(["email": "dana@example.com", "password": "wrong-password"])
        }, afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
        try await app.test(.POST, "v1/auth/login", beforeRequest: { req in
            try req.content.encode(["email": "nobody@example.com", "password": "whatever1"])
        }, afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    func testRefreshRotatesAndDetectsReuse() async throws {
        let session = try await register()
        let first = session.auth.refreshToken

        let second = try await refresh(first, expect: .ok)
        XCTAssertNotEqual(second, first)
        let third = try await refresh(XCTUnwrap(second), expect: .ok)

        // Replaying a rotated token revokes the whole family…
        _ = try await refresh(first, expect: .unauthorized)
        // …so even the newest token is now dead.
        _ = try await refresh(XCTUnwrap(third), expect: .unauthorized)
        let active = try await RefreshToken.query(on: app.db).filter(\.$revokedAt == nil).count()
        XCTAssertEqual(active, 0)
    }

    func testRefreshWithUnknownTokenFails() async throws {
        _ = try await refresh("not-a-real-token", expect: .unauthorized)
    }

    func testLogoutRevokesSession() async throws {
        let session = try await register()
        try await app.test(.POST, "v1/auth/logout", beforeRequest: { req in
            try req.content.encode(["refreshToken": session.auth.refreshToken])
        }, afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })
        _ = try await refresh(session.auth.refreshToken, expect: .unauthorized)
    }

    func testAppleSignInCreatesThenReusesIdentity() async throws {
        let first = try await social("apple", body: ["identityToken": "apple-sub-1|new@privaterelay.appleid.com|true", "displayName": "Apple User"])
        XCTAssertEqual(first.user.displayName, "Apple User")
        XCTAssertEqual(first.user.userType, .traveler)

        // Later sign-ins may omit the email; the identity link is used.
        let again = try await social("apple", body: ["identityToken": "apple-sub-1||true"])
        XCTAssertEqual(again.user.id, first.user.id)
    }

    func testGoogleSignInLinksByVerifiedEmail() async throws {
        let existing = try await register(email: "linked@example.com")
        let google = try await social("google", body: ["idToken": "google-sub-9|Linked@example.com|true"])
        XCTAssertEqual(google.user.id, existing.userID)
        let value10 = try await AuthIdentity.query(on: app.db).count()
        XCTAssertEqual(value10, 1)
    }

    /// Pre-account hijacking: an attacker registers the victim's address with a password before the
    /// victim ever signs in. The victim's verified Google sign-in claims the account and locks the attacker out.
    func testVerifiedSocialSignInClaimsAccountRegisteredWithUnverifiedEmail() async throws {
        let attacker = try await register(email: "victim@x.com", password: "attacker-pass")
        let unverified = try await User.find(email: "victim@x.com", on: app.db)
        XCTAssertNil(unverified?.emailVerifiedAt)

        let victim = try await social("google", body: ["idToken": "google-victim|victim@x.com|true"])
        XCTAssertEqual(victim.user.id, attacker.userID, "same account, now owned by the verified identity")

        let claimed = try await User.find(email: "victim@x.com", on: app.db)
        XCTAssertNotNil(claimed?.emailVerifiedAt)
        XCTAssertNil(claimed?.passwordHash)
        try await app.test(.POST, "v1/auth/login", beforeRequest: { req in
            try req.content.encode(["email": "victim@x.com", "password": "attacker-pass"])
        }, afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
        _ = try await refresh(attacker.auth.refreshToken, expect: .unauthorized)
        _ = try await refresh(victim.refreshToken, expect: .ok)
    }

    func testLinkingToAVerifiedAccountKeepsItsSessions() async throws {
        let apple = try await social("apple", body: ["identityToken": "apple-sub-7|both@x.com|true"])
        let google = try await social("google", body: ["idToken": "google-sub-7|both@x.com|true"])
        XCTAssertEqual(google.user.id, apple.user.id)
        _ = try await refresh(apple.refreshToken, expect: .ok)
        let identities = try await AuthIdentity.query(on: app.db).count()
        XCTAssertEqual(identities, 2)
    }

    func testSocialSignInRefusesToLinkUnverifiedEmail() async throws {
        try await register(email: "victim@example.com")
        try await app.test(.POST, "v1/auth/google", beforeRequest: { req in
            try req.content.encode(["idToken": "attacker|victim@example.com|false"])
        }, afterResponse: { res async in
            self.assertError(res, .conflict, "conflict")
        })
    }

    func testExpiredAndWrongTypeAccessTokensAreRejected() async throws {
        let session = try await register()
        let userID = try XCTUnwrap(UUID(uuidString: session.userID))

        let expired = try await app.jwt.keys.sign(
            AccessTokenPayload(userID: userID, role: .traveler, issuedAt: Date().addingTimeInterval(-3600), ttl: 900)
        )
        try await app.test(.GET, "v1/me", headers: bearer(expired), afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })

        try await app.test(.GET, "v1/me", headers: bearer("garbage.token.value"), afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    // MARK: - Helpers

    private func refresh(_ token: String, expect status: HTTPStatus) async throws -> String? {
        var next: String?
        try await app.test(.POST, "v1/auth/refresh", beforeRequest: { req in
            try req.content.encode(["refreshToken": token])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, status, res.body.string)
            if status == .ok {
                next = try res.content.decode(AuthResponse.self).refreshToken
            } else {
                self.assertError(res, status, "unauthorized")
            }
        })
        return next
    }

    private func social(_ provider: String, body: [String: String]) async throws -> AuthResponse {
        var response: AuthResponse?
        try await app.test(.POST, "v1/auth/\(provider)", beforeRequest: { req in
            try req.content.encode(body)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            response = try res.content.decode(AuthResponse.self)
        })
        return try XCTUnwrap(response)
    }
}
