//
//  APIClientTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Synchronization
import Testing
@testable import Dalil

struct APIClientTests {

  // MARK: - Helpers
  private func makeClient(tokens: AuthTokens? = nil,
                          handler: @escaping StubURLProtocol.Handler) -> (APIClient, InMemoryTokenStore) {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    let store = InMemoryTokenStore(tokens: tokens)
    return (APIClient(baseURL: baseURL, tokenStore: store, session: session), store)
  }

  // MARK: - Requests & Decoding

  @Test func buildsVersionedURLWithQuery() async throws {
    let (client, _) = makeClient { request in
      #expect(request.url?.path() == "/v1/places")
      let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
      #expect(items.contains(URLQueryItem(name: "category", value: "historical")))
      #expect(items.contains(URLQueryItem(name: "limit", value: "20")))
      #expect(!items.contains { $0.name == "cursor" || $0.name == "q" })
      #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
      return .json(200, #"{ "items": [], "nextCursor": null }"#)
    }

    let page = try await client.send(PlaceEndpoints.list(category: "historical", query: nil, cursor: nil, limit: 20))
    #expect(page.items.isEmpty)
    #expect(page.nextCursor == nil)
  }

  @Test func decodesDatesWithAndWithoutFractionalSeconds() async throws {
    let json = """
    { "items": [\(Fixtures.place(createdAt: "2026-11-03T10:15:00Z")), \(Fixtures.place(createdAt: "2026-11-03T10:15:00.250+03:00"))],
      "nextCursor": "abc" }
    """
    let (client, _) = makeClient { _ in .json(200, json) }

    let page = try await client.send(PlaceEndpoints.list(category: nil, query: nil, cursor: nil, limit: 20)).toDomain { $0.toDomain() }

    #expect(page.items.count == 2)
    #expect(page.nextCursor == "abc")
    #expect(page.items[0].createdAt == Date(timeIntervalSince1970: 1_793_700_900))
    let fractional = try #require(page.items.last?.createdAt.timeIntervalSince1970)
    #expect(abs(fractional - (1_793_700_900 - 3 * 3600 + 0.25)) < 0.001)
  }

  @Test func encodesCamelCaseBody() async throws {
    let (client, _) = makeClient(tokens: Fixtures.tokens()) { request in
      let body = try? JSONSerialization.jsonObject(with: request.bodyData ?? Data()) as? [String: Any]
      #expect(request.httpMethod == "PATCH")
      #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
      #expect(body?["displayName"] as? String == "Sara")
      #expect(body?["bio"] == nil)
      return .json(200, Fixtures.user())
    }

    let user = try await client.send(UserEndpoints.updateMe(UpdateMeRequestDTO(UserProfileUpdate(displayName: "Sara")))).toDomain()
    #expect(user.displayName == "Sara")
  }

  @Test func noContentDecodesToEmptyResponse() async throws {
    let (client, _) = makeClient(tokens: Fixtures.tokens()) { _ in .json(204, "") }
    _ = try await client.send(UserEndpoints.deleteMe)
  }

  // MARK: - Error Mapping

  @Test(arguments: [
    (404, #"{ "error": true, "code": "not_found", "reason": "Post not found" }"#, DataError.notFound),
    (403, #"{ "error": true, "code": "forbidden", "reason": "Author only" }"#, DataError.forbidden),
    (409, #"{ "error": true, "code": "conflict", "reason": "Email taken" }"#, DataError.conflict),
    (422, #"{ "error": true, "code": "validation_failed", "reason": "text is too long" }"#, DataError.validation(reason: "text is too long")),
    (400, #"{ "error": true, "code": "bad_request", "reason": "Bad cursor" }"#, DataError.validation(reason: "Bad cursor")),
    (500, #"{ "error": true, "code": "internal", "reason": "boom" }"#, DataError.server),
    (502, "<html>Bad gateway</html>", DataError.server),
    (404, "", DataError.notFound)
  ])
  func mapsErrorResponses(status: Int, body: String, expected: DataError) async {
    let (client, _) = makeClient { _ in .json(status, body) }

    await #expect(throws: expected) {
      try await client.send(PlaceEndpoints.place(id: "x"))
    }
  }

  @Test func malformedBodyIsDecodingError() async {
    let (client, _) = makeClient { _ in .json(200, #"{ "id": 42 }"#) }

    await #expect(throws: DataError.decoding) {
      try await client.send(PlaceEndpoints.place(id: "x"))
    }
  }

  @Test func transportFailureIsNetworkError() async {
    let store = InMemoryTokenStore()
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    /// Unregistered host → the stub fails with `URLError(.cannotFindHost)`.
    let client = APIClient(baseURL: URL(string: "https://unregistered.test")!, tokenStore: store, session: URLSession(configuration: configuration))

    await #expect(throws: DataError.network) {
      try await client.send(AchievementEndpoints.all)
    }
  }

  @Test func requiredAuthWithoutTokenFailsWithoutRequest() async {
    let hits = Counter()
    let (client, _) = makeClient { _ in hits.increment(); return .json(200, Fixtures.user()) }

    await #expect(throws: DataError.unauthorized) {
      try await client.send(UserEndpoints.me)
    }
    #expect(hits.count == 0)
  }

  // MARK: - Refresh

  @Test func refreshesOnceOn401ThenRetries() async throws {
    let refreshes = Counter()
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "r1")) { request in
      switch request.url?.path() {
      case "/v1/auth/refresh":
        refreshes.increment()
        let body = try? JSONSerialization.jsonObject(with: request.bodyData ?? Data()) as? [String: String]
        #expect(body?["refreshToken"] == "r1")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        return .json(200, Fixtures.authResponse(access: "new", refresh: "r2"))
      default:
        return request.bearerToken == "new" ? .json(200, Fixtures.user()) : .json(401, #"{ "error": true, "code": "unauthorized", "reason": "expired" }"#)
      }
    }

    let user = try await client.send(UserEndpoints.me)

    #expect(user.displayName == "Sara")
    #expect(refreshes.count == 1)
    #expect(store.load()?.accessToken == "new")
    #expect(store.load()?.refreshToken == "r2")
  }

  @Test func concurrent401sShareOneRefresh() async throws {
    let refreshes = Counter()
    let (client, _) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "r1")) { request in
      if request.url?.path() == "/v1/auth/refresh" {
        refreshes.increment()
        Thread.sleep(forTimeInterval: 0.2)
        return .json(200, Fixtures.authResponse(access: "new", refresh: "r2"))
      }
      return request.bearerToken == "new" ? .json(200, Fixtures.user()) : .json(401, "")
    }

    try await withThrowingTaskGroup(of: UserDTO.self) { group in
      for _ in 0..<5 {
        group.addTask { try await client.send(UserEndpoints.me) }
      }
      var count = 0
      for try await _ in group { count += 1 }
      #expect(count == 5)
    }
    #expect(refreshes.count == 1)
  }

  @Test func rejectedRefreshClearsSessionAndSignalsExpiry() async throws {
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "revoked")) { _ in
      .json(401, #"{ "error": true, "code": "unauthorized", "reason": "revoked" }"#)
    }

    await #expect(throws: DataError.unauthorized) {
      try await client.send(UserEndpoints.me)
    }
    #expect(store.load() == nil)

    var iterator = client.sessionExpired.makeAsyncIterator()
    let signal: Void? = await iterator.next()
    #expect(signal != nil)
  }

  @Test func optionalAuthFallsBackToAnonymousWhenRefreshFails() async throws {
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "revoked")) { request in
      switch (request.url?.path(), request.bearerToken) {
      case ("/v1/posts", nil): return .json(200, #"{ "items": [\#(Fixtures.post(likedByMe: false))], "nextCursor": null }"#)
      default: return .json(401, "")
      }
    }

    let page = try await client.send(PostEndpoints.list(category: nil, placeId: nil, authorId: nil, cursor: nil, limit: 20))
    #expect(page.items.first?.likedByMe == false)
    #expect(store.load() == nil)
  }

  @Test func transientRefreshFailureKeepsSession() async {
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "r1")) { request in
      request.url?.path() == "/v1/auth/refresh" ? .json(503, "") : .json(401, "")
    }

    await #expect(throws: DataError.server) {
      try await client.send(UserEndpoints.me)
    }
    #expect(store.load()?.refreshToken == "r1")
  }

  @Test func rateLimitedRefreshKeepsSessionAndSurfacesTheError() async {
    let expiries = Counter()
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "r1")) { request in
      request.url?.path() == "/v1/auth/refresh"
        ? .json(429, #"{ "error": true, "code": "bad_request", "reason": "Too many requests." }"#)
        : .json(401, "")
    }
    let watcher = Task { for await _ in client.sessionExpired { expiries.increment() } }
    defer { watcher.cancel() }

    await #expect(throws: DataError.validation(reason: "Too many requests.")) {
      try await client.send(UserEndpoints.me)
    }
    #expect(store.load()?.refreshToken == "r1")
    try? await Task.sleep(for: .milliseconds(50))
    #expect(expiries.count == 0)
  }

  @Test func undecodableRefreshResponseKeepsSession() async {
    let (client, store) = makeClient(tokens: Fixtures.tokens(access: "old", refresh: "r1")) { request in
      request.url?.path() == "/v1/auth/refresh" ? .json(200, #"{ "unexpected": true }"#) : .json(401, "")
    }

    await #expect(throws: DataError.decoding) {
      try await client.send(UserEndpoints.me)
    }
    #expect(store.load()?.refreshToken == "r1")
    #expect(store.load()?.accessToken == "old")
  }

  // MARK: - Uploads

  @Test func uploadAttachesTokenOnlyForOwnServer() async throws {
    let ownServerToken = Mutex<String?>(nil)
    let (session, baseURL) = StubURLProtocol.make { request in
      switch request.url?.path() {
      case "/v1/uploads":
        let upload = request.url!.deletingLastPathComponent().appending(path: "uploads/local/abc.jpg").absoluteString
        return .json(200, #"{ "uploadURL": "\#(upload)", "method": "PUT", "headers": { "Content-Type": "image/jpeg" }, "publicURL": "https://cdn.dalil.app/abc.jpg" }"#)
      case "/v1/uploads/local/abc.jpg":
        #expect(request.httpMethod == "PUT")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "image/jpeg")
        ownServerToken.withLock { $0 = request.bearerToken }
        return .json(200, "")
      default:
        return .json(404, "")
      }
    }
    let client = APIClient(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: Fixtures.tokens(access: "a1")), session: session)
    let repository = await APIUploadRepository(client: client)

    let url = try await repository.upload(ImageUpload(data: Data([0xFF, 0xD8]), contentType: .jpeg), kind: .post)

    #expect(url == "https://cdn.dalil.app/abc.jpg")
    #expect(ownServerToken.withLock { $0 } == "a1")
  }
}
