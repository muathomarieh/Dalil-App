@testable import App
import Fluent
import XCTVapor

final class UsersTests: AppTestCase {
    func testMeRequiresAuth() async throws {
        try await app.test(.GET, "v1/me", afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    func testGetMe() async throws {
        let session = try await register(email: "me@example.com", displayName: "Me")
        try await app.test(.GET, "v1/me", headers: bearer(session.token), afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            let user = try res.content.decode(UserDTO.self)
            XCTAssertEqual(user.email, "me@example.com")
            XCTAssertEqual(user.stats.level, 1)
            XCTAssertEqual(user.stats.nextLevelXP, 200, "the server owns the levelling rule")
            XCTAssertEqual(user.stats.currentTitle, "Beginner Explorer")
            XCTAssertEqual(user.settings, .default)
        })
    }

    func testPatchMeMergesSettingsAndValidatesAvatar() async throws {
        let session = try await register()
        try await app.test(.PATCH, "v1/me", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(UpdateMeRequest(
                displayName: "Renamed", bio: "Hello", avatarURL: nil,
                settings: UserSettingsPatch(language: "ar", isDarkTheme: false)
            ))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            let user = try res.content.decode(UserDTO.self)
            XCTAssertEqual(user.displayName, "Renamed")
            XCTAssertEqual(user.bio, "Hello")
            XCTAssertEqual(user.settings.language, "ar")
            XCTAssertFalse(user.settings.isDarkTheme)
            XCTAssertTrue(user.settings.pushNotifications)
        })

        try await app.test(.PATCH, "v1/me", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(["avatarURL": "https://evil.example.com/x.jpg"])
        }, afterResponse: { res async in
            self.assertError(res, .unprocessableEntity, "validation_failed")
        })
    }

    func testUserSummary() async throws {
        let session = try await register(displayName: "Summary")
        try await app.test(.GET, "v1/users/\(session.userID)", headers: bearer(session.token), afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            let summary = try res.content.decode(UserSummaryDTO.self)
            XCTAssertEqual(summary.displayName, "Summary")
            XCTAssertEqual(summary.level, 1)
        })
        try await app.test(.GET, "v1/users/\(UUID())", headers: bearer(session.token), afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testDeleteMeCascadesOwnedData() async throws {
        let doomed = try await register(email: "doomed@example.com")
        let survivor = try await register(email: "survivor@example.com")

        let doomedPost = try await createPost(token: doomed.token, text: "mine")
        let survivorPost = try await createPost(token: survivor.token, text: "theirs")
        try await app.test(.PUT, "v1/posts/\(survivorPost)/like", headers: bearer(doomed.token), afterResponse: { _ async in })
        try await app.test(.PUT, "v1/posts/\(doomedPost)/like", headers: bearer(survivor.token), afterResponse: { _ async in })
        try await app.test(.POST, "v1/auth/google", beforeRequest: { req in
            try req.content.encode(["idToken": "g-doomed|doomed@example.com|true"])
        }, afterResponse: { _ async in })

        try await app.test(.DELETE, "v1/me", headers: bearer(doomed.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })

        let value5 = try await User.find(email: "doomed@example.com", on: app.db)
        XCTAssertNil(value5)
        let value6 = try await count("posts")
        XCTAssertEqual(value6, 1)
        let value7 = try await count("post_likes")
        XCTAssertEqual(value7, 0)
        let value8 = try await count("auth_identities")
        XCTAssertEqual(value8, 0)
        let value9 = try await RefreshToken.query(on: app.db).count()
        XCTAssertEqual(value9, 1) // survivor's only
        let remaining = try await Post.find(UUID(uuidString: survivorPost), on: app.db)
        XCTAssertEqual(remaining?.likesCount, 0, "trigger must decrement on cascaded like deletion")

        // The old access token no longer resolves to an account.
        try await app.test(.GET, "v1/me", headers: bearer(doomed.token), afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    private func createPost(token: String, text: String) async throws -> String {
        var id: String?
        try await app.test(.POST, "v1/posts", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(["text": text, "category": "personal"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            id = try res.content.decode(PostDTO.self).id
        })
        return try XCTUnwrap(id)
    }
}
