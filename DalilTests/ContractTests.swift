//
//  ContractTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

/// The app ⇄ Supabase contract:
/// - camelCase JSON of the Store RPCs / Edge Functions decodes with the app's DTOs, and every
///   enum-like value is one the app knows (no silent fallback);
/// - every column a row DTO selects exists in `supabase/migrations`;
/// - one canonical App Store catalog: reference-data migration == in-memory sample data == simulated App Store.
struct ContractTests {

  private let decoder = JSONCoding.makeDecoder()

  private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    try decoder.decode(T.self, from: data)
  }

  @Test func storeRPCAndFunctionJSONDecodes() throws {
    let checkout = try decode(CheckoutResponseDTO.self, ContractFixtures.checkoutResponse).toDomain(media: Fixtures.media)
    #expect(PaymentStatus(rawValue: checkout.payment.status.rawValue) == .requiresAction)
    #expect(checkout.order.status == .pendingPayment)
    #expect(checkout.order.totalMinor == checkout.order.subtotalMinor + checkout.order.shippingMinor)

    let paid = try decode(OrderDTO.self, ContractFixtures.order)
    #expect(OrderStatus(rawValue: paid.status) == .paid)
    #expect(try decode([EntitlementDTO].self, ContractFixtures.entitlements).isEmpty)

    let sellerOrders = try decode(PageDTO<SellerOrderDTO>.self, ContractFixtures.sellerOrdersPage).items
    #expect(sellerOrders.allSatisfy { OrderStatus(rawValue: $0.status) != nil && $0.id != $0.orderId })
    #expect(sellerOrders.allSatisfy { RefundStatus(rawValue: $0.refundStatus) != nil })
    let stats = try decode(SellerStatsDTO.self, ContractFixtures.sellerStats).toDomain()
    #expect(stats.revenueThisMonth.currency == "JOD")
  }

  @Test func errorBodyMapsByCode() throws {
    let body = try decode(APIErrorBody.self, ContractFixtures.errorBody)
    #expect(body.code == "not_found")
    #expect(APIError.map(status: 404, data: ContractFixtures.errorBody) == .notFound)
  }

  @Test func appStoreCatalogMatchesTheMigration() throws {
    let sql = try Migrations.text()
    let ids = Set(sql.matches(of: /com\.dalil\.[a-z]+(\.[a-z]+)+/).map { String($0.output.0) })
    #expect(ids.count == 6)
    #expect(ids == Set(CommerceSampleData.products.compactMap(\.appStoreProductId)))
    #expect(ids == Set(PreviewAppStoreClient.defaultCatalog.map(\.appStoreProductId)))
  }

  /// `ai-chat/actions.ts` and the app name the same screens and post categories.
  @Test func guideActionsMatchTheServer() throws {
    let source = try String(contentsOf: Migrations.directory().deletingLastPathComponent()
      .appending(path: "functions/ai-chat/actions.ts"), encoding: .utf8)
    func names(_ constant: String) throws -> Set<String> {
      let line = try #require(source.split(separator: "\n").first { $0.hasPrefix("export const \(constant) = [") })
      return Set(line.matches(of: /"([a-z_]+)"/).map { String($0.output.1) })
    }
    #expect(try names("SCREENS") == Set(AgentScreen.allCases.map(\.rawValue)))
    #expect(try names("POST_CATEGORIES") == Set(CommunityCategories.allCases.map(\.postCategory.rawValue)))
  }

  @Test(arguments: [
    ProfileRowDTO.columns, UserSettingsRowDTO.columns, UserSummaryRowDTO.columns, PlaceRowDTO.columns,
    ARExperienceRowDTO.columns, AchievementRowDTO.columns, UserAchievementRowDTO.columns,
    ProductRowDTO.columns, ProductRowDTO.ownedColumns, SellerProfileRowDTO.columns, CartItemRowDTO.columns,
    OrderRowDTO.columns, EntitlementRowDTO.columns, ReviewRowDTO.columns, PostCommentRowDTO.columns
  ])
  func selectedColumnsExistInTheSchema(columns: String) throws {
    let words = try Migrations.words()
    for column in Migrations.identifiers(inSelect: columns) {
      #expect(words.contains(column), "`\(column)` is not defined by supabase/migrations")
    }
  }

  @Test func profilesAreNeverSelectedWithStar() {
    #expect(!ProfileRowDTO.columns.contains("*"))
    #expect(!ProfileRowDTO.columns.split(separator: ",").contains("role"), "role is not granted to clients")
  }
}

/// The SQL in `supabase/migrations`, read from the repository checkout (the simulator can read host paths).
enum Migrations {

  static func directory() -> URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "supabase/migrations", directoryHint: .isDirectory)
  }

  static func text() throws -> String {
    let files = try FileManager.default.contentsOfDirectory(at: directory(), includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "sql" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    try #require(!files.isEmpty, "no migrations at \(directory().path)")
    return try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
  }

  static func words() throws -> Set<String> {
    Set(try text().lowercased().split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init))
  }

  /// Column / table / computed-field names of a PostgREST select (`a,b,alias:table!inner(c,d)`).
  static func identifiers(inSelect select: String) -> [String] {
    select.split { ",()".contains($0) }
      .flatMap { $0.split(separator: ":").map(String.init) }
      .map { $0.split(separator: "!").first.map(String.init) ?? $0 }
      .filter { !$0.isEmpty && !["seller", "product"].contains($0) } // embed aliases, not schema names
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
