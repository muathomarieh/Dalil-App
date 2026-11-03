@testable import App
import Fluent
import JWT
import XCTVapor

/// Base class: boots the app against `dalil_test`, migrates once per process and truncates
/// every table before each test.
class AppTestCase: XCTestCase {
    var app: Application!

    nonisolated(unsafe) private static var migrated = false

    override func setUp() async throws {
        try await super.setUp()
        app = try await Application.make(.testing)
        try await configure(app)
        app.identityVerifier = FakeIdentityVerifier()
        app.appleTransactionVerifier = FakeAppleVerifier()

        if !Self.migrated {
            try await app.autoRevert()
            try await app.autoMigrate()
            Self.migrated = true
        }
        try await (app.db as any Database).execute([
            """
            TRUNCATE users, auth_identities, refresh_tokens, places, ar_experiences, posts, post_likes, achievements,
                user_achievements, seller_profiles, products, cart_items, orders, order_items, order_fulfillments,
                payment_events, entitlements CASCADE
            """,
        ])
        try? FileManager.default.removeItem(atPath: app.config.localStorageRoot + "/media")
        try FileManager.default.createDirectory(atPath: app.config.localStorageRoot + "/media", withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try await app.asyncShutdown()
        app = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    struct Session {
        let auth: AuthResponse
        var token: String { auth.accessToken }
        var userID: String { auth.user.id }
    }

    @discardableResult
    func register(
        email: String = "user\(UUID().uuidString.prefix(8))@example.com",
        password: String = "password123",
        displayName: String = "Tester",
        userType: String = "Traveler"
    ) async throws -> Session {
        var session: Session?
        try await app.test(.POST, "v1/auth/register", beforeRequest: { req in
            try req.content.encode(["email": email, "password": password, "displayName": displayName, "userType": userType])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            session = Session(auth: try res.content.decode(AuthResponse.self))
        })
        return try XCTUnwrap(session)
    }

    func bearer(_ token: String) -> HTTPHeaders {
        var headers = HTTPHeaders()
        headers.bearerAuthorization = .init(token: token)
        return headers
    }

    func assertError(
        _ res: XCTHTTPResponse, _ status: HTTPStatus, _ code: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(res.status, status, res.body.string, file: file, line: line)
        let body = try? res.content.decode(ErrorBody.self)
        XCTAssertEqual(body?.error, true, file: file, line: line)
        XCTAssertEqual(body?.code.rawValue, code, file: file, line: line)
    }

    func count(_ table: String) async throws -> Int {
        let row = try await app.db.sql.raw("SELECT count(*)::int AS n FROM \(ident: table)").first()
        return try XCTUnwrap(row).decode(column: "n", as: Int.self)
    }
}

/// Treats the token string as `"<subject>|<email>|<verified>"`.
struct FakeIdentityVerifier: IdentityTokenVerifier {
    func verify(_ token: String, provider: IdentityProvider, on req: Request) async throws -> VerifiedIdentity {
        let parts = token.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { throw APIError.unauthorized("Invalid \(provider.rawValue) identity token.") }
        return VerifiedIdentity(
            subject: parts[0],
            email: parts[1].isEmpty ? nil : parts[1],
            emailVerified: parts[2] == "true",
            name: nil
        )
    }
}
