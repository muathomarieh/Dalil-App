//
//  CommerceAPITests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

/// §7 API repositories: paths, methods, bodies and decoding, against `StubURLProtocol`.
struct CommerceAPITests {

  // MARK: - Helpers
  private func makeClient(signedIn: Bool = true, handler: @escaping StubURLProtocol.Handler) -> APIClient {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    return APIClient(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: signedIn ? Fixtures.tokens() : nil), session: session)
  }

  private func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }

  private func body(_ request: URLRequest) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: request.bodyData ?? Data()) as? [String: Any]) ?? [:]
  }

  // MARK: - Browse

  @Test func browseSendsFiltersAndDecodesPage() async throws {
    let client = makeClient(signedIn: false) { request in
      #expect(request.httpMethod == "GET")
      #expect(request.url?.path() == "/v1/products")
      let query = self.query(request)
      #expect(query["kind"] == "physical")
      #expect(query["city"] == "Petra")
      #expect(query["q"] == "silver")
      #expect(query["sort"] == "priceAsc")
      #expect(query["limit"] == "20")
      #expect(query["category"] == nil)
      #expect(request.bearerToken == nil)
      return .json(200, #"{ "items": [\#(CommerceFixtures.product()), \#(CommerceFixtures.digitalProduct)], "nextCursor": "c2" }"#)
    }

    let page = try await APIStoreRepository(client: client)
      .products(ProductQuery(kind: .physical, city: "Petra", text: "silver", sort: .priceAsc), cursor: nil, limit: 20)

    #expect(page.nextCursor == "c2")
    #expect(page.items.count == 2)
    let pendant = page.items[0]
    #expect(pendant.price == Money(minorUnits: 38_500, currency: "JOD"))
    #expect(pendant.stock == 7)
    #expect(pendant.seller?.logoURL == nil)
    let tour = page.items[1]
    #expect(tour.kind == .digital)
    #expect(tour.seller == nil)
    #expect(tour.stock == nil)
    #expect(tour.appStoreProductId == "com.dalil.ar.petra.premium")
    #expect(tour.isOwned)
  }

  @Test func unknownKindWithAppStoreIdNeverBecomesPhysical() async throws {
    let json = CommerceFixtures.digitalProduct.replacingOccurrences(of: #""kind": "digital""#, with: #""kind": "bundle""#)
    let client = makeClient { _ in .json(200, json) }
    let product = try await APIStoreRepository(client: client).product(id: "x")
    #expect(product.kind == .digital)
    #expect(!product.isCartEligible)
  }

  // MARK: - Cart & Orders

  @Test func setsCartQuantityWithPut() async throws {
    let client = makeClient { request in
      #expect(request.httpMethod == "PUT")
      #expect(request.url?.path() == "/v1/me/cart/items/prod-1")
      #expect(self.body(request)["quantity"] as? Int == 2)
      #expect(request.bearerToken == "access-1")
      return .json(200, CommerceFixtures.cart(quantity: 2))
    }

    let cart = try await APICartRepository(client: client).setQuantity(2, productId: "prod-1")
    #expect(cart.itemCount == 2)
    #expect(cart.subtotal.minorUnits == 77_000)
    #expect(cart.containsPhysicalItems)
  }

  @Test func cartRequiresSignIn() async {
    let client = makeClient(signedIn: false) { _ in .json(200, CommerceFixtures.cart(quantity: 1)) }
    await #expect(throws: DataError.unauthorized) {
      try await APICartRepository(client: client).cart()
    }
  }

  @Test func createsOrderWithIdempotencyKeyAndAddress() async throws {
    let client = makeClient { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/v1/me/orders")
      let body = self.body(request)
      #expect(body["idempotencyKey"] as? String == "key-123")
      let address = body["shippingAddress"] as? [String: Any]
      #expect(address?["country"] as? String == "JO")
      #expect(address?["line2"] == nil)
      return .json(201, #"{ "order": \#(CommerceFixtures.order), "payment": { "provider": "mock", "status": "requiresAction", "clientSecret": "cs_1" } }"#)
    }

    let result = try await APIOrderRepository(client: client).create(shippingAddress: CommerceFixtures.address, idempotencyKey: "key-123")

    #expect(result.payment.status == .requiresAction)
    #expect(result.payment.redirectURL == nil)
    #expect(result.order.number == "DL-9B7E3D10")
    #expect(result.order.total.minorUnits == 43_000)
    #expect(result.order.items[1].productId == nil)
    #expect(result.order.items[1].sellerId == nil)
    #expect(result.order.shippingAddress?.postalCode == nil)
  }

  @Test func confirmsPaymentOnOrderPath() async throws {
    let paid = CommerceFixtures.order.replacingOccurrences(of: "pendingPayment", with: "paid")
    let client = makeClient { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/v1/me/orders/9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12/confirm-payment")
      return .json(200, paid)
    }
    let order = try await APIOrderRepository(client: client).confirmPayment(orderId: "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12", providerReference: nil)
    #expect(order.status == .paid)
  }

  @Test func declinedPaymentSurfacesServerReason() async {
    let client = makeClient { _ in .json(402, #"{ "error": true, "code": "payment_failed", "reason": "Card declined" }"#) }
    await #expect(throws: DataError.validation(reason: "Card declined")) {
      try await APIOrderRepository(client: client).confirmPayment(orderId: "o1", providerReference: "fail")
    }
  }

  // MARK: - Seller

  @Test func sellerOrderUpdateUsesOrderIdInPath() async throws {
    let client = makeClient { request in
      #expect(request.httpMethod == "PATCH")
      #expect(request.url?.path() == "/v1/me/seller/orders/9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12")
      let body = self.body(request)
      #expect(body["status"] as? String == "shipped")
      #expect(body["trackingNumber"] as? String == "JO-1")
      return .json(200, CommerceFixtures.sellerOrder)
    }

    let order = try await APISellerRepository(client: client)
      .updateOrder(orderId: "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12", SellerOrderUpdate(status: .shipped, trackingNumber: "JO-1"))
    #expect(order.status == .shipped)
    #expect(order.shippingAddress == nil)
    #expect(order.buyer?.avatarURL == nil)
  }

  @Test func sellerOrderOfADeletedBuyerDecodesWithRefundState() async throws {
    let client = makeClient { _ in .json(200, #"{ "items": [\#(CommerceFixtures.orphanedSellerOrder)], "nextCursor": null }"#) }

    let order = try #require(try await APISellerRepository(client: client).orders(status: nil, cursor: nil, limit: 20).items.first)
    #expect(order.buyer == nil)
    #expect(order.buyerName == "Deleted user")
    #expect(order.refundStatus == .required)
    #expect(order.refundLabel == "Refund pending")
    #expect(order.shippingAddress?.singleLine == "Amman, JO")
  }

  @Test func orderExposesPendingRefund() throws {
    let json = CommerceFixtures.order.replacingOccurrences(of: #""refundPendingMinor": 0"#, with: #""refundPendingMinor": 12500"#)
    let order = try JSONCoding.makeDecoder().decode(OrderDTO.self, from: Data(json.utf8)).toDomain()
    #expect(order.refundPendingMinor == 12_500)
    #expect(order.refundPending == Money(minorUnits: 12_500, currency: "JOD"))
    #expect(order.refundLabel == "Refund pending")

    var refunded = order
    refunded.refundPendingMinor = 0
    refunded.status = .refunded
    #expect(refunded.refundLabel == "Refunded")
  }

  @MainActor @Test func missingSellerProfileIsNilNotAnError() async throws {
    let client = makeClient { request in
      #expect(request.url?.path() == "/v1/me/seller")
      return .json(404, #"{ "error": true, "code": "not_found", "reason": "No seller profile" }"#)
    }
    let service = SellerService(repository: APISellerRepository(client: client), uploads: InMemoryUploadRepository())
    #expect(try await service.myProfile() == nil)
  }

  @Test func productPatchOmitsUnchangedFields() async throws {
    let client = makeClient { request in
      #expect(request.httpMethod == "PATCH")
      #expect(request.url?.path() == "/v1/me/seller/products/p1")
      let body = self.body(request)
      #expect(body.count == 1)
      #expect(body["isActive"] as? Bool == false)
      return .json(200, CommerceFixtures.product())
    }
    _ = try await APISellerRepository(client: client).updateProduct(id: "p1", ProductUpdate(isActive: false))
  }

  // MARK: - Entitlements

  @Test func submitsSignedTransaction() async throws {
    let client = makeClient { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/v1/me/entitlements/apple")
      #expect(self.body(request)["signedTransaction"] as? String == "header.payload.sig")
      return .json(200, #"[{ "productId": "d1", "appStoreProductId": "com.dalil.pro.monthly", "originalTransactionId": "2000000000000001", "purchasedAt": "2026-11-03T10:15:00Z", "expiresAt": "2026-12-03T10:15:00Z" }]"#)
    }

    let entitlements = try await APIEntitlementRepository(client: client).submitAppleTransaction(signedTransaction: "header.payload.sig")
    #expect(entitlements.count == 1)
    #expect(entitlements[0].expiresAt != nil)
    #expect(entitlements[0].isActive(at: Date(timeIntervalSince1970: 1_793_700_900)))
  }

  @Test func storeHomeDecodes() async throws {
    let client = makeClient(signedIn: false) { request in
      #expect(request.url?.path() == "/v1/store/home")
      return .json(200, """
      { "featured": [\(CommerceFixtures.product())], "digital": [\(CommerceFixtures.digitalProduct)], "experiences": [], "souvenirs": [],
        "topSellers": [{ "id": "s1", "userId": "u1", "storeName": "Rum Stars", "bio": "", "city": "Wadi Rum", "rating": 4.9,
                         "reviewCount": 10, "isVerified": true, "productCount": 3, "createdAt": "2026-11-01T08:00:00Z" }] }
      """)
    }
    let home = try await APIStoreRepository(client: client).home()
    #expect(home.featured.count == 1)
    #expect(home.digital.first?.isDigital == true)
    #expect(home.topSellers.first?.logoURL == nil)
  }
}
