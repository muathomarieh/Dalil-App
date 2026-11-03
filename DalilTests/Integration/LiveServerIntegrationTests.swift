//
//  LiveServerIntegrationTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
import UIKit
@testable import Dalil

/// End-to-end against a real, seeded local server, through the same wiring as the app
/// (`AppContainer.api`, i.e. `live()` minus the Keychain). Opt-in:
///
///     cd server && swift run App migrate --yes && swift run App seed && swift run App serve --port 8080
///     TEST_RUNNER_DALIL_INTEGRATION=1 xcodebuild test -scheme Dalil -only-testing:DalilTests/LiveServerIntegrationTests …
///
/// `DALIL_API_BASE_URL` (via `TEST_RUNNER_DALIL_API_BASE_URL`) overrides `http://localhost:8080`.
@Suite(.serialized, .enabled(if: LiveServer.isEnabled, "Set TEST_RUNNER_DALIL_INTEGRATION=1 and run the local server"))
@MainActor
struct LiveServerIntegrationTests {

  @Test func travelerToSellerJourney() async throws {
    let container = LiveServer.makeContainer()
    let auth = container.authService

    // Register → me
    let email = "it-\(UUID().uuidString.prefix(8).lowercased())@example.com"
    let password = "Integration123!"
    let registered = try await auth.signUpWithEmail(email: email, password: password, displayName: "Integration Tester", userType: .Traveler)
    #expect(registered.email == email)
    let me = try await container.userService.getCurrentUser()
    #expect(me.id == registered.id)
    #expect(me.stats.level == 1)
    #expect(me.stats.nextLevelXP == 200, "threshold comes from the server")

    // Places: list, search, detail, bundled asset images
    let places = try await container.placeService.getPlaces(category: nil, query: nil, cursor: nil)
    #expect(places.items.count >= 3)
    let search = try await container.placeService.getPlaces(category: nil, query: "petr", cursor: nil)
    let petra = try #require(search.items.first { $0.name == "Petra" })
    let detail = try await container.placeService.getPlace(id: petra.id)
    #expect(detail.images == ["petra5", "gate_for_petra", "petra6"])
    for image in places.items.flatMap(\.images) {
      #expect(UIImage(named: image) != nil, "seeded place image '\(image)' is a bundled asset")
    }
    _ = try await container.arExperienceService.getExperience(placeId: petra.id)

    // Post with an uploaded image (local storage driver) → like / unlike → server-side search
    let tag = "it\(UUID().uuidString.prefix(6).lowercased())"
    let draft = PostDraft(title: "Integration sunrise", text: "Testing the whole stack at Petra", hashtags: ["#\(tag)"], category: .historical, placeId: petra.id, location: "Wadi Musa")
    let post = try await container.postService.createPost(draft, images: [ImageUpload(data: LiveServer.pngData(), contentType: .png)])
    #expect(post.hashtags == [tag])
    #expect(post.placeName == "Petra")
    let imageURL = try #require(post.imageURLs.first.flatMap(URL.init(string:)))
    let (imageData, imageResponse) = try await URLSession.shared.data(from: imageURL)
    #expect((imageResponse as? HTTPURLResponse)?.statusCode == 200)
    #expect(UIImage(data: imageData) != nil)

    let liked = try await container.postService.setLiked(true, postId: post.id)
    #expect(liked == PostLikeState(likesCount: 1, likedByMe: true))
    let unliked = try await container.postService.setLiked(false, postId: post.id)
    #expect(unliked == PostLikeState(likesCount: 0, likedByMe: false))
    let found = try await container.postService.getPosts(PostFilter(query: "#\(tag)"), cursor: nil)
    #expect(found.items.map(\.id) == [post.id])
    let trending = try await container.postService.getPosts(PostFilter(sort: .trending), cursor: nil)
    #expect(!trending.items.isEmpty)

    // Store home → add a physical item from the demo seller → checkout with address → mock payment
    let store = container.commerce
    let storeConfig = try await store.store.config()
    #expect(storeConfig.checkoutEnabled, "local dev server runs the mock payment provider")
    let home = try await store.store.home()
    #expect(home.digital.count == 6)
    #expect(!home.featured.isEmpty && !home.souvenirs.isEmpty && !home.topSellers.isEmpty)
    let sellerId = LiveServer.demoSellerId
    let listing = try await store.store.browse(ProductQuery(kind: .physical, sellerId: sellerId), cursor: nil)
    let product = try #require(listing.items.first { ($0.stock ?? 2) >= 2 }, "demo seller has a physical item with 2+ in stock")

    try await store.cart.refresh()
    try await store.cart.add(product, quantity: 1)
    #expect(store.cart.itemCount == 1)
    let address = Address(fullName: "Integration Tester", phone: "+962790000000", line1: "Rainbow St 12", line2: nil, city: "Amman", country: "JO", postalCode: "11181")
    let checkout = try await store.orders.placeOrder(cart: store.cart.cart, shippingAddress: address, idempotencyKey: UUID().uuidString)
    #expect(checkout.order.status == .pendingPayment)
    #expect(checkout.order.shippingMinor == 2_500)
    let paid = try await store.orders.completePayment(for: checkout)
    #expect(paid.status == .paid)
    #expect(paid.refundPendingMinor == 0)
    // A second paid order, which the seller will cancel (→ refund).
    store.cart.reset()
    try await store.cart.add(product, quantity: 1)
    let second = try await store.orders.placeOrder(cart: store.cart.cart, shippingAddress: address, idempotencyKey: UUID().uuidString)
    let toRefund = try await store.orders.completePayment(for: second)
    store.cart.reset()

    // Seller (business@dalil.dev) sees the order, ships it, stats reflect it
    try await auth.signOut()
    let seller = try await auth.signInWithEmail(email: "business@dalil.dev", password: "DalilDemo123!")
    #expect(seller.userType == .Business)
    let sellerOrders = try await store.seller.orders(status: .paid, cursor: nil)
    let slice = try #require(sellerOrders.items.first { $0.orderId == paid.id })
    #expect(slice.buyer?.id == registered.id)
    #expect(slice.items.map(\.productId) == [product.id])
    let shipped = try await store.seller.updateOrder(slice, to: .shipped, trackingNumber: "IT-\(tag)")
    #expect(shipped.status == .shipped)
    let refundSlice = try #require(try await store.seller.orders(status: .paid, cursor: nil).items.first { $0.orderId == toRefund.id })
    let cancelled = try await store.seller.updateOrder(refundSlice, to: .cancelled, trackingNumber: nil)
    #expect(cancelled.status == .cancelled)
    #expect(cancelled.refundStatus == .refunded, "the mock provider refunds at once")
    let stats = try await store.seller.stats()
    #expect(stats.openOrders >= 1)
    #expect(stats.revenueThisMonth.minorUnits >= product.priceMinor)

    // Buyer sees the shipped order, then deletes the account
    try await auth.signOut()
    _ = try await auth.signInWithEmail(email: email, password: password)
    let order = try await store.orders.order(id: paid.id)
    #expect(order.status == .shipped)
    let refunded = try await store.orders.order(id: toRefund.id)
    #expect(refunded.status == .refunded)
    #expect(refunded.refundPendingMinor == 0)
    try await auth.deleteAccount()
    await #expect(throws: AuthError.invalidCredentials) {
      try await auth.signInWithEmail(email: email, password: password)
    }

    // The seller keeps the order, without the deleted buyer's personal data.
    _ = try await auth.signInWithEmail(email: "business@dalil.dev", password: "DalilDemo123!")
    let kept = try #require(try await store.seller.orders(status: .shipped, cursor: nil).items.first { $0.orderId == paid.id })
    #expect(kept.buyer == nil)
    #expect(kept.buyerName == "Deleted user")
    #expect(kept.shippingAddress?.fullName == "")
    #expect(kept.shippingAddress?.phone == "")
    #expect(kept.shippingAddress?.city == "Amman")
    try await auth.signOut()
  }
}

// MARK: - Support

@MainActor
enum LiveServer {
  nonisolated static var isEnabled: Bool { ProcessInfo.processInfo.environment["DALIL_INTEGRATION"] == "1" }

  /// "Wadi Musa Silver Workshop", owned by business@dalil.dev (server `StoreSeed`).
  static let demoSellerId = "db43f9ba-d2de-414a-9006-611fe001458a"

  static var baseURL: URL {
    ProcessInfo.processInfo.environment["DALIL_API_BASE_URL"].flatMap(URL.init(string:))
      ?? URL(string: "http://localhost:8080")!
  }

  /// The app's API wiring with tokens kept in memory, so tests never touch the Keychain.
  static func makeContainer() -> AppContainer {
    AppContainer.api(baseURL: baseURL, tokenStore: InMemoryTokenStore(), appStore: PreviewAppStoreClient())
  }

  static func pngData() -> Data {
    UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
      UIColor.systemOrange.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    }
  }
}
