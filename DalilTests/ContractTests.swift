//
//  ContractTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

/// Decodes real server responses (`ContractFixtures`) with the app's DTOs, and checks that every
/// enum-like value the server sends is one the app knows (no silent fallback).
struct ContractTests {

  private let decoder = JSONCoding.makeDecoder()

  private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    try decoder.decode(T.self, from: data)
  }

  @Test func authUsersPlacesAndAchievementsDecode() throws {
    let auth = try decode(AuthResponseDTO.self, ContractFixtures.authResponse)
    #expect(auth.expiresIn == 900)
    let user = try decode(UserDTO.self, ContractFixtures.user)
    #expect(UserType(rawValue: user.userType) != nil)
    #expect(user.stats.nextLevelXP > user.stats.currentXP, "server sends the next-level threshold")
    _ = try decode(UserSummaryDTO.self, ContractFixtures.userSummary)

    let places = try decode(PageDTO<PlaceDTO>.self, ContractFixtures.placesPage).items
      + [try decode(PlaceDTO.self, ContractFixtures.place)]
      + (try decode([PlaceDTO].self, ContractFixtures.trendingPlaces))
    #expect(!places.isEmpty)
    #expect(places.allSatisfy { PlaceCategory(rawValue: $0.category) != nil })

    let experience = try decode(ARExperienceDTO.self, ContractFixtures.arExperience).toDomain()
    #expect(experience.modelSource == .placeholder, "flat { type } with nil fields omitted")

    let achievements = try decode([AchievementDTO].self, ContractFixtures.achievements)
    #expect(achievements.allSatisfy { Achievement.AchievementRarity(rawValue: $0.rarity) != nil })
  }

  @Test func postsAndUploadsDecode() throws {
    _ = try decode(UploadTicketDTO.self, ContractFixtures.uploadTicket)
    let post = try decode(PostDTO.self, ContractFixtures.post)
    #expect(post.author.avatarURL == nil, "absent optional decodes as nil")
    #expect(post.hashtags == ["contract"])
    let page = try decode(PageDTO<PostDTO>.self, ContractFixtures.postsPage)
    #expect((page.items + [post]).allSatisfy { PostCategory(rawValue: $0.category) != nil })
    let like = try decode(LikeResponseDTO.self, ContractFixtures.likeResponse)
    #expect(like.likedByMe)
  }

  @Test func storeDecodes() throws {
    let home = try decode(StoreHomeDTO.self, ContractFixtures.storeHome)
    let products = home.featured + home.digital + home.experiences + home.souvenirs
      + (try decode(PageDTO<ProductDTO>.self, ContractFixtures.productsPage).items)
      + [try decode(ProductDTO.self, ContractFixtures.product)]
    #expect(products.allSatisfy { ProductKind(rawValue: $0.kind) != nil && ProductCategory(rawValue: $0.category) != nil })
    #expect(home.digital.allSatisfy { $0.seller == nil && $0.appStoreProductId != nil })
    // One canonical App Store catalog: server seed == in-memory sample data == simulated App Store.
    let serverIds = Set(home.digital.compactMap(\.appStoreProductId))
    #expect(serverIds.count == 6)
    #expect(serverIds == Set(CommerceSampleData.products.compactMap(\.appStoreProductId)))
    #expect(serverIds == Set(PreviewAppStoreClient.defaultCatalog.map(\.appStoreProductId)))
    _ = try decode(SellerProfileDTO.self, ContractFixtures.sellerProfile)

    let cart = try decode(CartDTO.self, ContractFixtures.cart)
    #expect(cart.itemCount == 1)
    let checkout = try decode(CheckoutResponseDTO.self, ContractFixtures.checkoutResponse).toDomain()
    #expect(PaymentStatus(rawValue: checkout.payment.status.rawValue) == .requiresAction)
    #expect(checkout.order.status == .pendingPayment)
    #expect(checkout.order.totalMinor == checkout.order.subtotalMinor + checkout.order.shippingMinor)

    let paid = try decode(OrderDTO.self, ContractFixtures.order)
    #expect(OrderStatus(rawValue: paid.status) == .paid)
    let orders = try decode(PageDTO<OrderDTO>.self, ContractFixtures.ordersPage).items
    #expect(orders.allSatisfy { OrderStatus(rawValue: $0.status) != nil })
    #expect(try decode([EntitlementDTO].self, ContractFixtures.entitlements).isEmpty)

    let sellerOrders = try decode(PageDTO<SellerOrderDTO>.self, ContractFixtures.sellerOrdersPage).items
    #expect(sellerOrders.allSatisfy { OrderStatus(rawValue: $0.status) != nil && $0.id != $0.orderId })
    let stats = try decode(SellerStatsDTO.self, ContractFixtures.sellerStats).toDomain()
    #expect(stats.revenueThisMonth.currency == "JOD")
  }

  @Test func errorBodyMapsByCode() throws {
    let body = try decode(APIErrorBody.self, ContractFixtures.errorBody)
    #expect(body.code == "not_found")
    #expect(APIError.map(status: 404, data: ContractFixtures.errorBody) == .notFound)
  }
}

// MARK: - Checkout availability

@MainActor
struct CheckoutAvailabilityTests {

  @Test func disabledCheckoutDecodesAndDisablesTheCTA() async throws {
    let dto = try JSONCoding.makeDecoder().decode(
      StoreConfigDTO.self,
      from: Data(#"{ "checkoutEnabled": false, "paymentProvider": "disabled", "currencies": ["EUR", "JOD", "USD"] }"#.utf8)
    )
    let config = dto.toDomain()
    #expect(!config.checkoutEnabled)

    let store = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: store)
    let viewModel = CartViewModel(cartService: CartService(repository: InMemoryCartRepository(store: commerce)), storeService: StubStoreService(config: config))
    await viewModel.load()
    #expect(!viewModel.isCheckoutEnabled)
  }

  @Test func unavailableErrorShowsServerReason() {
    let body = Data(#"{ "error": true, "code": "unavailable", "reason": "Checkout is not available yet." }"#.utf8)
    #expect(APIError.map(status: 503, data: body) == .validation(reason: "Checkout is not available yet."))
  }
}

private final class StubStoreService: StoreServiceProtocol {
  let configValue: StoreConfig
  init(config: StoreConfig) { configValue = config }
  func config() async throws -> StoreConfig { configValue }
  func home() async throws -> StoreHome { .empty }
  func browse(_ query: ProductQuery, cursor: String?) async throws -> Page<Product> { Page(items: [], nextCursor: nil) }
  func product(id: String) async throws -> Product { throw DataError.notFound }
  func seller(id: String) async throws -> SellerProfile { throw DataError.notFound }
}
