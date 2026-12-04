//
//  LiveSupabaseIntegrationTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
import UIKit
@testable import Dalil

/// End-to-end against a seeded local Supabase stack, through the same wiring as the app
/// (`AppContainer.supabase`, i.e. `live()` with the session kept in memory). Opt-in:
///
///     supabase start && supabase db reset && supabase functions serve      # from the repo root
///     TEST_RUNNER_DALIL_INTEGRATION=1 TEST_RUNNER_DALIL_SUPABASE_KEY=<anon key from `supabase status`> \
///       xcodebuild test -scheme Dalil -only-testing:DalilTests/LiveSupabaseIntegrationTests …
///
/// `TEST_RUNNER_DALIL_SUPABASE_URL` overrides `http://127.0.0.1:54321`. Uses the seeded accounts
/// (email confirmations are on, so a fresh sign-up cannot sign in) and never deletes them.
@Suite(.serialized, .enabled(if: LiveSupabase.isEnabled, "Set TEST_RUNNER_DALIL_INTEGRATION=1 and TEST_RUNNER_DALIL_SUPABASE_KEY, and run the local stack"))
@MainActor
struct LiveSupabaseIntegrationTests {

  @Test func travelerToSellerJourney() async throws {
    let container = LiveSupabase.makeContainer()
    let auth = container.authService

    // Seeded traveler → profile from profiles + user_settings
    let traveler = try await auth.signInWithEmail(email: "traveler@dalil.dev", password: "DalilDemo123!")
    #expect(traveler.userType == .Traveler)
    #expect(traveler.stats.nextLevelXP == (traveler.stats.level + 1) * 100, "threshold comes from SQL")

    // Places: search RPC, detail, place-images bucket URLs, AR experience
    let places = try await container.placeService.getPlaces(category: nil, query: nil, cursor: nil)
    #expect(places.items.count >= 3)
    let search = try await container.placeService.getPlaces(category: nil, query: "petr", cursor: nil)
    let petra = try #require(search.items.first { $0.name == "Petra" })
    let petraImages = try await container.placeService.getPlace(id: petra.id).images
    #expect(petraImages.map { $0.components(separatedBy: "/place-images/").last } == ["petra/petra-monastery.jpg", "petra/petra-royal-tombs.jpg", "petra/petra-siq.jpg"])
    for image in places.items.flatMap(\.images) {
      #expect(image.contains("/storage/v1/object/public/place-images/"), "seeded place image '\(image)' is a place-images URL")
    }
    _ = try await container.arExperienceService.getExperience(placeId: petra.id)

    // Post with an uploaded image → like / unlike → search
    let tag = "it\(UUID().uuidString.prefix(6).lowercased())"
    let draft = PostDraft(title: "Integration sunrise", text: "Testing the whole stack at Petra", hashtags: ["#\(tag)"], category: .historical, placeId: petra.id, location: "Wadi Musa")
    let post = try await container.postService.createPost(draft, images: [ImageUpload(data: LiveSupabase.pngData(), contentType: .png)])
    #expect(post.hashtags == [tag])
    #expect(post.placeName == "Petra")
    let imageURL = try #require(post.imageURLs.first.flatMap(URL.init(string:)))
    let (imageData, imageResponse) = try await URLSession.shared.data(from: imageURL)
    #expect((imageResponse as? HTTPURLResponse)?.statusCode == 200)
    #expect(UIImage(data: imageData) != nil)
    #expect(try await container.postService.setLiked(true, postId: post.id) == PostLikeState(likesCount: 1, likedByMe: true))
    #expect(try await container.postService.setLiked(false, postId: post.id) == PostLikeState(likesCount: 0, likedByMe: false))
    #expect(try await container.postService.getPosts(PostFilter(query: "#\(tag)"), cursor: nil).items.map(\.id) == [post.id])
    #expect(!(try await container.postService.getPosts(PostFilter(sort: .trending), cursor: nil).items.isEmpty))
    try await container.postService.deletePost(id: post.id)

    // Store: home → cart → checkout (mock provider in the local seed) → pay
    let store = container.commerce
    #expect(try await store.store.config().checkoutEnabled, "the local seed switches the provider to mock")
    let home = try await store.store.home()
    #expect(home.digital.count == 6)
    #expect(!home.featured.isEmpty && !home.souvenirs.isEmpty && !home.topSellers.isEmpty)
    let listing = try await store.store.browse(ProductQuery(kind: .physical, sellerId: LiveSupabase.demoSellerId), cursor: nil)
    let product = try #require(listing.items.first { ($0.stock ?? 2) >= 2 }, "demo seller has a physical item with 2+ in stock")
    try await store.cart.refresh()
    store.cart.reset()
    try await store.cart.add(product, quantity: 1)
    let address = Address(fullName: "Integration Tester", phone: "+962790000000", line1: "Rainbow St 12", line2: nil, city: "Amman", country: "JO", postalCode: "11181")
    let checkout = try await store.orders.placeOrder(cart: store.cart.cart, shippingAddress: address, idempotencyKey: UUID().uuidString)
    #expect(checkout.order.status == .pendingPayment)
    #expect(checkout.order.shippingMinor == 2_500)
    let paid = try await store.orders.completePayment(for: checkout)
    #expect(paid.status == .paid)
    store.cart.reset()

    // Seller (business@dalil.dev) ships it
    try await auth.signOut()
    let seller = try await auth.signInWithEmail(email: "business@dalil.dev", password: "DalilDemo123!")
    #expect(seller.userType == .Business)
    let slice = try #require(try await store.seller.orders(status: .paid, cursor: nil).items.first { $0.orderId == paid.id })
    #expect(slice.buyer?.id == traveler.id)
    let shipped = try await store.seller.updateOrder(slice, to: .shipped, trackingNumber: "IT-\(tag)")
    #expect(shipped.status == .shipped)
    #expect(try await store.seller.stats().openOrders >= 1)

    // Buyer sees it shipped
    try await auth.signOut()
    _ = try await auth.signInWithEmail(email: "traveler@dalil.dev", password: "DalilDemo123!")
    #expect(try await store.orders.order(id: paid.id).status == .shipped)
    try await auth.signOut()
  }
}

// MARK: - Support

@MainActor
enum LiveSupabase {
  nonisolated static var environment: [String: String] { ProcessInfo.processInfo.environment }
  nonisolated static var isEnabled: Bool { environment["DALIL_INTEGRATION"] == "1" && environment["DALIL_SUPABASE_KEY"] != nil }

  /// "Wadi Musa Silver Workshop", owned by business@dalil.dev (`supabase/seeds/02_store.sql`).
  static let demoSellerId = "db43f9ba-d2de-414a-9006-611fe001458a"

  static var config: SupabaseConfig {
    SupabaseConfig(
      url: environment["DALIL_SUPABASE_URL"].flatMap(URL.init(string:)) ?? URL(string: "http://127.0.0.1:54321")!,
      publishableKey: environment["DALIL_SUPABASE_KEY"] ?? ""
    )
  }

  /// The app's Supabase wiring with the session kept in memory, so tests never touch the Keychain.
  static func makeContainer() -> AppContainer {
    AppContainer.supabase(
      client: SupabaseClientFactory.make(config, authStorage: InMemoryAuthStorage()),
      projectURL: config.url,
      appStore: PreviewAppStoreClient()
    )
  }

  static func pngData() -> Data {
    UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
      UIColor.systemOrange.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    }
  }
}
