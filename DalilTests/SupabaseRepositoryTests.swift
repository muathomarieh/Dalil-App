//
//  SupabaseRepositoryTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase
import Synchronization
import Testing
@testable import Dalil

/// `Supabase*Repository` against `StubURLProtocol` through a real `SupabaseClient`: the PostgREST /
/// Storage / Functions requests they send, and how responses and errors map to models / `DataError`.
@MainActor
struct SupabaseRepositoryTests {

  // MARK: - Helpers

  private struct Backend {
    let client: SupabaseClient
    let media: StorageMedia
  }

  private func makeBackend(handler: @escaping StubURLProtocol.Handler) -> Backend {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    let client = SupabaseClientFactory.make(
      SupabaseConfig(url: baseURL, publishableKey: "publishable-key"),
      authStorage: InMemoryAuthStorage(), session: session, autoRefreshToken: false
    )
    return Backend(client: client, media: StorageMedia(projectURL: baseURL))
  }

  /// Signs the client in through a stubbed `/auth/v1/token` so later requests carry `access-1`.
  private func signIn(_ backend: Backend) async throws {
    _ = try await backend.client.auth.signIn(email: "sara@dalil.app", password: "password1")
  }

  private static let sessionJSON = """
  { "access_token": "access-1", "token_type": "bearer", "expires_in": 3600, "expires_at": 4102444800,
    "refresh_token": "refresh-1",
    "user": { "id": "\(Fixtures.userId)", "aud": "authenticated", "role": "authenticated", "email": "sara@dalil.app",
              "app_metadata": { "provider": "email" }, "user_metadata": {},
              "created_at": "2026-11-03T10:15:00Z", "updated_at": "2026-11-03T10:15:00Z" } }
  """

  private nonisolated func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { "\($0)&\($1)" })
  }

  private nonisolated func body(_ request: URLRequest) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: request.bodyData ?? Data()) as? [String: Any]) ?? [:]
  }

  // MARK: - Places

  @Test func placeListCallsSearchRPCAndPagesWithAKeysetCursor() async throws {
    let calls = Counter()
    let backend = makeBackend { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/rest/v1/rpc/search_places")
      let body = self.body(request)
      #expect(body["p_limit"] as? Int == 21, "one probe row more than the page")
      calls.increment()
      if calls.count == 1 {
        #expect(body["p_q"] as? String == "pet")
        #expect(body["p_cursor_id"] == nil)
        let rows = (0..<21).map { Fixtures.place(id: String(format: "00000000-0000-4000-8000-%012d", $0)) }
        return .json(200, "[\(rows.joined(separator: ","))]")
      }
      #expect(body["p_cursor_created_at"] as? String == "2026-11-03T10:15:00.654321Z")
      #expect(body["p_cursor_id"] as? String == "00000000-0000-4000-8000-000000000019")
      return .json(200, "[\(Fixtures.place())]")
    }
    let repository = SupabasePlaceRepository(client: backend.client, media: backend.media)

    let first = try await repository.list(category: nil, query: " pet ", cursor: nil, limit: 20)
    #expect(first.items.count == 20)
    let next = try #require(first.nextCursor)
    let second = try await repository.list(category: nil, query: "pet", cursor: next, limit: 20)
    #expect(second.items.count == 1)
    #expect(second.nextCursor == nil)
  }

  @Test func missingRowIsNotFound() async {
    let backend = makeBackend { _ in
      .json(406, #"{ "code": "PGRST116", "details": "The result contains 0 rows", "hint": null, "message": "JSON object requested, multiple (or no) rows returned" }"#)
    }
    await #expect(throws: DataError.notFound) {
      try await SupabasePlaceRepository(client: backend.client, media: backend.media).get(id: "x")
    }
  }

  // MARK: - Store

  @Test func browseSendsFiltersSortAndKeysetAsPostgRESTQuery() async throws {
    let cursor = KeysetCursor.encode(ProductsCursor(sort: "priceAsc", value: "38500", id: "p9"))
    let backend = makeBackend { request in
      #expect(request.httpMethod == "GET")
      #expect(request.url?.path() == "/rest/v1/products")
      let query = self.query(request)
      #expect(query["is_active"] == "eq.true")
      #expect(query["kind"] == "eq.physical")
      #expect(query["city"] == "ilike.Petra")
      #expect(query["search_vector"] == "fts(simple).silver:*")
      #expect(query["order"] == "price_minor.asc.nullslast,id.asc.nullslast")
      #expect(query["or"] == #"(price_minor.gt."38500",and(price_minor.eq."38500",id.gt.p9))"#)
      #expect(query["limit"] == "21")
      #expect(query["select"]?.contains("is_owned") == true)
      return .json(200, "[\(Fixtures.product())]")
    }
    let page = try await SupabaseStoreRepository(client: backend.client, media: backend.media)
      .products(ProductQuery(kind: .physical, city: "Petra", text: "silver", sort: .priceAsc), cursor: cursor, limit: 20)
    #expect(page.items.first?.seller?.storeName == "Nabataean Silver House")
    #expect(page.nextCursor == nil)
  }

  @Test func cursorFromAnotherSortIsRejectedBeforeAnyRequest() async {
    let backend = makeBackend { _ in
      Issue.record("no request expected")
      return .json(500, "")
    }
    let cursor = KeysetCursor.encode(ProductsCursor(sort: "newest", value: "2026-11-01T08:00:00Z", id: "p1"))
    await #expect(throws: DataError.self) {
      try await SupabaseStoreRepository(client: backend.client, media: backend.media)
        .products(ProductQuery(sort: .rating), cursor: cursor, limit: 20)
    }
  }

  @Test func storeSQLErrorsMapByHintAndStatus() async {
    let backend = makeBackend { request in
      #expect(request.url?.path() == "/rest/v1/rpc/store_config")
      return .json(503, #"{ "code": "PT503", "details": null, "hint": "unavailable", "message": "Checkout is not available yet." }"#)
    }
    await #expect(throws: DataError.validation(reason: "Checkout is not available yet.")) {
      try await SupabaseStoreRepository(client: backend.client, media: backend.media).config()
    }
  }

  // MARK: - Bug reports

  @Test func bugReportInsertsOnlyTheClientColumns() async throws {
    let sent = Mutex<[String: Any]>([:])
    let backend = makeBackend { [self] request in
      #expect(request.url?.path() == "/rest/v1/bug_reports")
      #expect(request.httpMethod == "POST")
      sent.withLock { $0 = body(request) }
      return .json(201, "")
    }
    let draft = BugReportDraft(category: .crash, title: "App closes", description: "It closes on the AR tour.",
                               appVersion: "1.0 (1)", osVersion: "iOS 26.5", deviceModel: "iPhone18,1")

    try await SupabaseBugReportRepository(client: backend.client).submit(draft)

    let body = sent.withLock { $0 }
    #expect(body["category"] as? String == "crash")
    #expect(body["title"] as? String == "App closes")
    #expect(body["app_version"] as? String == "1.0 (1)")
    #expect(body["os_version"] as? String == "iOS 26.5")
    #expect(body["device_model"] as? String == "iPhone18,1")
    #expect(body["user_id"] == nil && body["status"] == nil)
  }

  @Test func tooManyBugReportsShowTheServerMessage() async {
    let backend = makeBackend { _ in
      .json(429, #"{ "code": "PT429", "details": null, "hint": "rate_limited", "message": "You have sent a lot of reports today. Please try again tomorrow." }"#)
    }
    let draft = BugReportDraft(category: .bug, title: "Map freezes", description: "The map freezes on Petra.")
    await #expect(throws: DataError.validation(reason: "You have sent a lot of reports today. Please try again tomorrow.")) {
      try await SupabaseBugReportRepository(client: backend.client).submit(draft)
    }
  }

  @Test func checkoutInvokesTheEdgeFunctionWithTheIdempotencyKey() async throws {
    let backend = makeBackend { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/functions/v1/checkout")
      let body = self.body(request)
      #expect(body["idempotencyKey"] as? String == "key-1")
      #expect((body["shippingAddress"] as? [String: Any])?["city"] as? String == "Amman")
      return .json(201, String(decoding: ContractFixtures.checkoutResponse, as: UTF8.self))
    }
    let result = try await SupabaseOrderRepository(client: backend.client, media: backend.media)
      .create(shippingAddress: CommerceFixtures.address, idempotencyKey: "key-1")
    #expect(result.order.status == .pendingPayment)
  }

  @Test func declinedPaymentSurfacesTheFunctionReason() async {
    let backend = makeBackend { request in
      #expect(request.url?.path() == "/functions/v1/checkout/orders/o1/confirm-payment")
      return .json(402, #"{ "error": true, "code": "payment_failed", "reason": "Card declined." }"#)
    }
    await #expect(throws: DataError.validation(reason: "Card declined.")) {
      try await SupabaseOrderRepository(client: backend.client, media: backend.media).confirmPayment(orderId: "o1", providerReference: "fail")
    }
  }

  @Test func sellerOrdersPassTheRPCCursorThroughAndResolveBuyerAvatars() async throws {
    let backend = makeBackend { request in
      #expect(request.url?.path() == "/rest/v1/rpc/seller_orders")
      let body = self.body(request)
      #expect(body["p_status"] as? String == "paid")
      #expect(body["p_cursor"] as? String == "2026-11-03T10:15:00Z_abc")
      return .json(200, """
      { "items": [{ "id": "s1", "orderId": "o1", "buyer": { "id": "u1", "displayName": "Sara", "avatarPath": "u1/a.jpg", "level": 2 },
                    "items": [], "subtotalMinor": 1000, "currency": "JOD", "status": "paid", "refundStatus": "none",
                    "createdAt": "2026-11-03T10:15:00Z", "updatedAt": "2026-11-03T10:15:00Z" }],
        "nextCursor": "next-opaque" }
      """)
    }
    let page = try await SupabaseSellerRepository(client: backend.client, media: backend.media)
      .orders(status: .paid, cursor: "2026-11-03T10:15:00Z_abc", limit: 20)
    #expect(page.nextCursor == "next-opaque")
    #expect(page.items.first?.buyer?.avatarURL == backend.media.publicPrefix(for: .avatars) + "u1/a.jpg")
  }

  // MARK: - Signed in

  @Test func orderListOrdersTheEmbeddedLinesLikeMyOrder() async throws {
    let backend = makeBackend { request in
      switch request.url?.path() {
      case "/auth/v1/token":
        return .json(200, Self.sessionJSON)
      case "/rest/v1/orders":
        let query = self.query(request)
        #expect(query["buyer_id"] == "eq.\(Fixtures.userId)")
        #expect(query["order"] == "created_at.desc.nullslast,id.desc.nullslast")
        #expect(query["order_items.order"] == "created_at.asc.nullslast,title.asc.nullslast,id.asc.nullslast")
        return .json(200, "[]")
      default:
        Issue.record("Unexpected request \(request.url?.path() ?? "")")
        return .json(404, "{}")
      }
    }
    try await signIn(backend)
    let page = try await SupabaseOrderRepository(client: backend.client, media: backend.media).list(cursor: nil, limit: 20)
    #expect(page.items.isEmpty && page.nextCursor == nil)
  }

  @Test func meCombinesProfileSettingsAndSessionEmail() async throws {
    let backend = makeBackend { request in
      switch request.url?.path() {
      case "/auth/v1/token":
        return .json(200, Self.sessionJSON)
      case "/rest/v1/profiles":
        #expect(request.bearerToken == "access-1")
        #expect(self.query(request)["select"] == ProfileRowDTO.columns)
        #expect(self.query(request)["id"] == "eq.\(Fixtures.userId)")
        return .json(200, Fixtures.profile())
      case "/rest/v1/user_settings":
        #expect(self.query(request)["user_id"] == "eq.\(Fixtures.userId)")
        return .json(200, Fixtures.settings)
      default:
        return .json(404, "")
      }
    }
    try await signIn(backend)

    let user = try await SupabaseUserRepository(client: backend.client, media: backend.media).me()
    #expect(user.email == "sara@dalil.app")
    #expect(user.settings.language == "ar")
    #expect(user.avatarURL == backend.media.publicPrefix(for: .avatars) + "\(Fixtures.userId)/me.jpg")
  }

  @Test func uploadPutsTheFileUnderTheUsersFolderAndReturnsItsPublicURL() async throws {
    let uploadedPath = Mutex<String?>(nil)
    let backend = makeBackend { request in
      switch request.url?.path() {
      case "/auth/v1/token":
        return .json(200, Self.sessionJSON)
      case let path? where path.hasPrefix("/storage/v1/object/post-images/"):
        #expect(request.httpMethod == "POST")
        uploadedPath.withLock { $0 = String(path.dropFirst("/storage/v1/object/post-images/".count)) }
        return .json(200, #"{ "Key": "post-images/x", "Id": "1" }"#)
      default:
        return .json(404, "")
      }
    }
    try await signIn(backend)

    let url = try await SupabaseUploadRepository(client: backend.client)
      .upload(ImageUpload(data: Data([0x89, 0x50]), contentType: .png), kind: .post)
    let path = try #require(uploadedPath.withLock { $0 })
    #expect(path.hasPrefix("\(Fixtures.userId)/") && path.hasSuffix(".png"))
    #expect(url == backend.media.publicPrefix(for: .postImages) + path)
    #expect(backend.media.storedValue(for: url, in: .postImages) == path, "the post row will store the path")
  }

  @Test func signedOutCartIsUnauthorizedWithoutARequest() async {
    let backend = makeBackend { _ in
      Issue.record("no request expected")
      return .json(500, "")
    }
    await #expect(throws: DataError.unauthorized) {
      try await SupabaseCartRepository(client: backend.client, media: backend.media).cart()
    }
  }

  @Test func deleteAccountInvokesTheEdgeFunction() async throws {
    let calls = Counter()
    let backend = makeBackend { request in
      switch request.url?.path() {
      case "/auth/v1/token":
        return .json(200, Self.sessionJSON)
      case "/functions/v1/delete-account":
        #expect(request.httpMethod == "POST")
        #expect(request.bearerToken == "access-1")
        calls.increment()
        return Response(status: 204, body: Data())
      default:
        return .json(404, "")
      }
    }
    try await signIn(backend)
    try await SupabaseUserRepository(client: backend.client, media: backend.media).deleteMe()
    #expect(calls.count == 1)
  }

  @Test func emailSignUpSendsProfileMetadata() async throws {
    let backend = makeBackend { request in
      #expect(request.url?.path() == "/auth/v1/signup")
      let data = self.body(request)["data"] as? [String: Any]
      #expect(data?["displayName"] as? String == "Sara")
      #expect(data?["userType"] as? String == "Business")
      // Email confirmations on: a user, no session.
      return .json(200, #"{ "id": "\#(Fixtures.userId)", "aud": "authenticated", "email": "sara@dalil.app", "app_metadata": {}, "user_metadata": {}, "created_at": "2026-11-03T10:15:00Z", "updated_at": "2026-11-03T10:15:00Z" }"#)
    }
    let signedIn = try await SupabaseAuthRepository(client: backend.client)
      .signUp(email: "sara@dalil.app", password: "password1", displayName: "Sara", userType: .Business)
    #expect(!signedIn)
  }
}

private typealias Response = StubURLProtocol.Response
