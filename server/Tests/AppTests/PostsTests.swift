@testable import App
import Fluent
import XCTVapor

final class PostsTests: AppTestCase {
    func testCreatePost() async throws {
        try await SeedData.seed(on: app.db, includeDemoUsers: false, passwords: app.password.async)
        let session = try await register(displayName: "Poster")
        let body = CreatePostRequest(
            title: "Hi", text: "Hello Petra", hashtags: ["#petra", "Petra", " jordan "], category: .historical,
            placeId: UUID(uuidString: "7782cc42-6029-4891-99a4-ae9b14eebc34"), location: "Wadi Musa", imageURLs: []
        )
        try await app.test(.POST, "v1/posts", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(body)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            let post = try res.content.decode(PostDTO.self)
            XCTAssertEqual(post.author.displayName, "Poster")
            XCTAssertEqual(post.hashtags, ["petra", "jordan"])
            XCTAssertEqual(post.placeName, "Petra")
            XCTAssertEqual(post.likesCount, 0)
            XCTAssertFalse(post.likedByMe)
        })
    }

    func testCreatePostValidation() async throws {
        let session = try await register()
        let cases: [[String: AnyEncodable]] = [
            ["text": "", "category": "food"],
            ["text": .init(String(repeating: "a", count: 501)), "category": "food"],
            ["text": "x", "category": "nope"],
            ["text": "x", "category": "food", "imageURLs": .init(Array(repeating: "http://localhost:8080/media/post-\(UUID().uuidString.lowercased()).jpg", count: 5))],
            ["text": "x", "category": "food", "imageURLs": .init(["https://elsewhere.example.com/a.jpg"])],
            ["text": "x", "category": "food", "placeId": .init(UUID().uuidString)],
        ]
        for body in cases {
            try await app.test(.POST, "v1/posts", headers: bearer(session.token), beforeRequest: { req in
                try req.content.encode(body, as: .json)
            }, afterResponse: { res async in
                self.assertError(res, .unprocessableEntity, "validation_failed")
            })
        }
        try await app.test(.POST, "v1/posts", beforeRequest: { req in
            try req.content.encode(["text": "x", "category": "food"])
        }, afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })
    }

    func testImageOnlyPostIsAllowed() async throws {
        let session = try await register()
        let url = "http://localhost:8080/media/post-\(UUID().uuidString.lowercased()).jpg"
        try await app.test(.POST, "v1/posts", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(["category": AnyEncodable("food"), "imageURLs": AnyEncodable([url])], as: .json)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            XCTAssertEqual(try res.content.decode(PostDTO.self).imageURLs, [url])
        })
    }

    func testLikeIsIdempotentAndCountIsConsistent() async throws {
        let alice = try await register()
        let bob = try await register()
        let postID = try await createPost(alice.token)

        for _ in 0..<2 {
            let state = try await likeRequest(.PUT, postID, alice.token)
            XCTAssertEqual(state.likesCount, 1)
            XCTAssertTrue(state.likedByMe)
        }
        let value1 = try await likeRequest(.PUT, postID, bob.token).likesCount
        XCTAssertEqual(value1, 2)

        let asAlice = try await fetch(postID, token: alice.token)
        XCTAssertTrue(asAlice.likedByMe)
        XCTAssertEqual(asAlice.likesCount, 2)
        let anonymous = try await fetch(postID, token: nil)
        XCTAssertFalse(anonymous.likedByMe)

        for _ in 0..<2 {
            let state = try await likeRequest(.DELETE, postID, alice.token)
            XCTAssertEqual(state.likesCount, 1)
            XCTAssertFalse(state.likedByMe)
        }
        let value2 = try await count("post_likes")
        XCTAssertEqual(value2, 1)

        try await app.test(.PUT, "v1/posts/\(UUID())/like", headers: bearer(alice.token), afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testOnlyAuthorCanEditOrDelete() async throws {
        let author = try await register()
        let other = try await register()
        let postID = try await createPost(author.token)

        try await app.test(.PATCH, "v1/posts/\(postID)", headers: bearer(other.token), beforeRequest: { req in
            try req.content.encode(["text": "hijacked"])
        }, afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        try await app.test(.DELETE, "v1/posts/\(postID)", headers: bearer(other.token), afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })

        try await app.test(.PATCH, "v1/posts/\(postID)", headers: bearer(author.token), beforeRequest: { req in
            try req.content.encode(["text": "edited", "category": "adventure"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            let post = try res.content.decode(PostDTO.self)
            XCTAssertEqual(post.text, "edited")
            XCTAssertEqual(post.category, .adventure)
        })
        try await app.test(.DELETE, "v1/posts/\(postID)", headers: bearer(author.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })
        try await app.test(.GET, "v1/posts/\(postID)", afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testFeedPaginationAndFilters() async throws {
        let alice = try await register()
        let bob = try await register()
        var created: [String] = []
        for _ in 0..<3 { created.append(try await createPost(alice.token, category: "food")) }
        created.append(try await createPost(bob.token, category: "culture"))

        var page = try await feed("v1/posts?limit=3")
        XCTAssertEqual(page.items.map(\.id), Array(created.reversed().prefix(3)))
        let next = try XCTUnwrap(page.nextCursor)
        page = try await feed("v1/posts?limit=3&cursor=\(next)")
        XCTAssertEqual(page.items.map(\.id), [created[0]])
        XCTAssertNil(page.nextCursor)

        let value3 = try await feed("v1/posts?authorId=\(bob.userID)").items.count
        XCTAssertEqual(value3, 1)
        let value4 = try await feed("v1/posts?category=food").items.count
        XCTAssertEqual(value4, 3)
    }

    func testSearchMatchesTitleHashtagsAndTextAsPrefixes() async throws {
        let alice = try await register()
        let treasury = try await createPost(alice.token, body: [
            "title": "Sunrise at the Treasury", "text": "Pink stone at 6am", "category": "historical", "hashtags": .init(["#Petra"]),
        ])
        let knafeh = try await createPost(alice.token, body: [
            "text": "Best knafeh in downtown Amman", "category": "food", "hashtags": .init(["FoodJo"]),
        ])
        _ = try await createPost(alice.token, body: ["text": "Floating in the Dead Sea", "category": "adventure"])

        let byHashtag = try await feed("v1/posts?q=petr").items.map(\.id)
        XCTAssertEqual(byHashtag, [treasury], "hashtags are searchable, prefix match")
        let withHash = try await feed("v1/posts?q=%23petra").items.map(\.id)
        XCTAssertEqual(withHash, [treasury], "a leading # is ignored")
        let byText = try await feed("v1/posts?q=KNAF").items.map(\.id)
        XCTAssertEqual(byText, [knafeh], "case-insensitive")
        let allTerms = try await feed("v1/posts?q=treasury%20sunrise").items.map(\.id)
        XCTAssertEqual(allTerms, [treasury], "every term must match")
        let none = try await feed("v1/posts?q=zzz").items
        XCTAssertTrue(none.isEmpty)
        let filtered = try await feed("v1/posts?q=amman&category=historical").items
        XCTAssertTrue(filtered.isEmpty, "q combines with filters")
        let blank = try await feed("v1/posts?q=%20%23%20").items.count
        XCTAssertEqual(blank, 3, "a query without letters or digits is ignored")
    }

    func testTrendingOrdersByRecentLikesWithAStableCursor() async throws {
        let alice = try await register()
        let fans = [try await register(), try await register(), try await register()]
        let a = try await createPost(alice.token)
        let b = try await createPost(alice.token)
        let c = try await createPost(alice.token)
        let d = try await createPost(alice.token)

        _ = try await likeRequest(.PUT, a, fans[0].token)
        _ = try await likeRequest(.PUT, b, fans[0].token)
        _ = try await likeRequest(.PUT, b, fans[1].token)
        for fan in fans { _ = try await likeRequest(.PUT, c, fan.token) }
        // C's likes are older than the 7-day window, so they don't count.
        try await app.db.sql.raw("UPDATE post_likes SET created_at = now() - interval '8 days' WHERE post_id = \(bind: UUID(uuidString: c))").run()

        var page = try await feed("v1/posts?sort=trending&limit=2")
        XCTAssertEqual(page.items.map(\.id), [b, a])
        let cursor = try XCTUnwrap(page.nextCursor)

        // Likes arriving mid-scroll don't reshuffle the next page.
        for fan in fans { _ = try await likeRequest(.PUT, d, fan.token) }
        page = try await feed("v1/posts?sort=trending&limit=2&cursor=\(cursor)")
        XCTAssertEqual(page.items.map(\.id), [d, c], "ties (0 likes in window) are newest first")
        XCTAssertNil(page.nextCursor)

        let fresh = try await feed("v1/posts?sort=trending").items.map(\.id)
        XCTAssertEqual(fresh, [d, b, a, c])

        try await app.test(.GET, "v1/posts?sort=popular", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })
        try await app.test(.GET, "v1/posts?cursor=\(cursor)", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })
    }

    // MARK: - Helpers

    private func createPost(_ token: String, body: [String: AnyEncodable]) async throws -> String {
        var id: String?
        try await app.test(.POST, "v1/posts", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(body, as: .json)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            id = try res.content.decode(PostDTO.self).id
        })
        return try XCTUnwrap(id)
    }

    private func createPost(_ token: String, category: String = "personal") async throws -> String {
        var id: String?
        try await app.test(.POST, "v1/posts", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(["text": "post", "category": category])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            id = try res.content.decode(PostDTO.self).id
        })
        return try XCTUnwrap(id)
    }

    private func likeRequest(_ method: HTTPMethod, _ postID: String, _ token: String) async throws -> PostLikes.State {
        var state: PostLikes.State?
        try await app.test(method, "v1/posts/\(postID)/like", headers: bearer(token), afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            state = try res.content.decode(PostLikes.State.self)
        })
        return try XCTUnwrap(state)
    }

    private func fetch(_ postID: String, token: String?) async throws -> PostDTO {
        var post: PostDTO?
        try await app.test(.GET, "v1/posts/\(postID)", headers: token.map(bearer) ?? [:], afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            post = try res.content.decode(PostDTO.self)
        })
        return try XCTUnwrap(post)
    }

    private func feed(_ path: String) async throws -> App.Page<PostDTO> {
        var page: App.Page<PostDTO>?
        try await app.test(.GET, path, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            page = try res.content.decode(App.Page<PostDTO>.self)
        })
        return try XCTUnwrap(page)
    }
}

/// Lets tests build heterogeneous JSON bodies.
struct AnyEncodable: Encodable, ExpressibleByStringLiteral, @unchecked Sendable {
    private let encodeValue: (any Encoder) throws -> Void

    init<T: Encodable>(_ value: T) {
        encodeValue = { try value.encode(to: $0) }
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    func encode(to encoder: any Encoder) throws {
        try encodeValue(encoder)
    }
}
