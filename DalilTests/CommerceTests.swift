//
//  CommerceTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

// MARK: - Money

struct MoneyTests {

  private let enUS = Locale(identifier: "en_US")

  @Test func jodHasThreeMinorDigits() {
    let money = Money(minorUnits: 12_500, currency: "JOD")
    #expect(money.minorDigits == 3)
    #expect(money.amount == Decimal(string: "12.5"))
    #expect(Money(minorUnits: 1999, currency: "USD").amount == Decimal(string: "19.99"))
    #expect(Money(minorUnits: 500, currency: "JPY").amount == 500)
  }

  @Test func formatsWithCurrencyPrecision() {
    #expect(Money(minorUnits: 1999, currency: "USD").formatted(locale: enUS) == "$19.99")
    let fractional = Money(minorUnits: 12_500, currency: "JOD").formatted(locale: enUS)
    #expect(fractional.contains("JOD"))
    #expect(fractional.contains("12.500"))
    /// Whole amounts drop the fraction.
    let whole = Money(minorUnits: 25_000, currency: "JOD").formatted(locale: enUS)
    #expect(whole.contains("25"))
    #expect(!whole.contains("."))
  }

  @Test func parsesUserInputExactly() {
    #expect(Money(parsing: "12.5", currency: "JOD", locale: enUS)?.minorUnits == 12_500)
    #expect(Money(parsing: "0.125", currency: "JOD", locale: enUS)?.minorUnits == 125)
    #expect(Money(parsing: "19.99", currency: "USD", locale: enUS)?.minorUnits == 1999)
    #expect(Money(parsing: "1.2345", currency: "JOD", locale: enUS) == nil)
    #expect(Money(parsing: "-3", currency: "JOD", locale: enUS) == nil)
    #expect(Money(parsing: "abc", currency: "JOD", locale: enUS) == nil)
  }

  @Test func arithmeticStaysInMinorUnits() {
    let unit = Money(minorUnits: 24_750, currency: "JOD")
    #expect((unit * 3).minorUnits == 74_250)
    #expect((unit + Money(minorUnits: 2_500, currency: "JOD")).minorUnits == 27_250)
  }
}

// MARK: - Cart Service

@MainActor
struct CartServiceTests {

  /// Records what the service showed while the request was in flight, then succeeds or fails.
  final class ScriptedCartRepository: CartRepositoryProtocol {
    var error: Error?
    var onSetQuantity: (() -> Void)?
    private(set) var calls: [(productId: String, quantity: Int)] = []

    func cart() async throws -> Cart { .empty }

    func setQuantity(_ quantity: Int, productId: String) async throws -> Cart {
      calls.append((productId, quantity))
      onSetQuantity?()
      if let error { throw error }
      let product = CommerceSampleData.products.first { $0.id == productId }!
      return Cart.empty.settingQuantity(quantity, for: product)
    }

    func clear() async throws {}
  }

  private let pendant = CommerceSampleData.products.first { $0.id == "phys-sun-pendant" }!

  @Test func appliesOptimisticallyThenKeepsServerCart() async throws {
    let repository = ScriptedCartRepository()
    let service = CartService(repository: repository)
    var countDuringRequest = -1
    repository.onSetQuantity = { countDuringRequest = service.itemCount }

    try await service.add(pendant, quantity: 2)

    #expect(countDuringRequest == 2)
    #expect(service.itemCount == 2)
    #expect(service.cart.subtotalMinor == pendant.priceMinor * 2)
    #expect(repository.calls.map(\.quantity) == [2])
  }

  @Test func rollsBackWhenTheServerRefuses() async throws {
    let repository = ScriptedCartRepository()
    let service = CartService(repository: repository)
    try await service.add(pendant, quantity: 1)

    repository.error = DataError.validation(reason: "Only 1 left in stock.")
    var countDuringRequest = -1
    repository.onSetQuantity = { countDuringRequest = service.itemCount }

    await #expect(throws: DataError.validation(reason: "Only 1 left in stock.")) {
      try await service.setQuantity(3, for: pendant)
    }
    #expect(countDuringRequest == 3)
    #expect(service.itemCount == 1)
    #expect(service.cart.quantity(of: pendant.id) == 1)
  }

  @Test func digitalItemsNeverReachTheCart() async {
    let repository = ScriptedCartRepository()
    let service = CartService(repository: repository)
    let guide = CommerceSampleData.products.first { $0.isDigital }!

    await #expect(throws: CommerceError.digitalNotInCart) {
      try await service.add(guide, quantity: 1)
    }
    #expect(repository.calls.isEmpty)
    #expect(service.itemCount == 0)
  }

  @Test func inMemoryCartEnforcesStock() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let service = CartService(repository: InMemoryCartRepository(store: CommerceSampleData.makeStore(base: base)))
    let cuff = CommerceSampleData.products.first { $0.id == "phys-treasury-cuff" }!  // stock 3

    try await service.setQuantity(3, for: cuff)
    #expect(service.itemCount == 3)
    await #expect(throws: CommerceError.self) {
      try await service.add(cuff, quantity: 1)
    }
    #expect(service.itemCount == 3)
  }
}

// MARK: - Order Service

@MainActor
struct OrderServiceTests {

  final class SpyOrderRepository: OrderRepositoryProtocol {
    private(set) var createCalls = 0
    func create(shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult {
      createCalls += 1
      throw DataError.server
    }
    func list(cursor: String?, limit: Int) async throws -> Page<Order> { .empty }
    func get(id: String) async throws -> Order { throw DataError.notFound }
    func confirmPayment(orderId: String, providerReference: String?) async throws -> Order { throw DataError.notFound }
  }

  private func cart(_ ids: [String]) -> Cart {
    ids.reduce(Cart.empty) { cart, id in
      cart.settingQuantity(1, for: CommerceSampleData.products.first { $0.id == id }!)
    }
  }

  @Test func requiresAddressWhenCartHasPhysicalItems() async {
    let repository = SpyOrderRepository()
    let service = OrderService(repository: repository, cart: InMemoryCartRepository(store: CommerceSampleData.makeStore(base: SampleData.makeStore(signedIn: true))))

    await #expect(throws: CommerceError.addressRequired) {
      try await service.placeOrder(cart: cart(["phys-sun-pendant", "exp-rum-sunset"]), shippingAddress: nil, idempotencyKey: "k1")
    }
    #expect(repository.createCalls == 0)
  }

  @Test func rejectsInvalidAddressBeforeCallingTheServer() async {
    let repository = SpyOrderRepository()
    let service = OrderService(repository: repository, cart: InMemoryCartRepository(store: CommerceSampleData.makeStore(base: SampleData.makeStore(signedIn: true))))
    var address = CommerceFixtures.address
    address.phone = "12"

    #expect(service.addressIssues(address).keys.contains(.phone))
    await #expect(throws: CommerceError.self) {
      try await service.placeOrder(cart: cart(["phys-sun-pendant"]), shippingAddress: address, idempotencyKey: "k1")
    }
    #expect(repository.createCalls == 0)
  }

  @Test func experiencesOnlyNeedNoAddress() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: base)
    let cartService = CartService(repository: InMemoryCartRepository(store: commerce))
    let service = OrderService(repository: InMemoryOrderRepository(store: commerce), cart: InMemoryCartRepository(store: commerce))
    try await cartService.add(CommerceSampleData.products.first { $0.id == "exp-rum-sunset" }!, quantity: 2)

    let result = try await service.placeOrder(cart: cartService.cart, shippingAddress: nil, idempotencyKey: "exp-only")
    #expect(result.order.shippingAddress == nil)
    #expect(result.order.shippingMinor == 0)
    #expect(result.order.totalMinor == 110_000)

    let paid = try await service.completePayment(for: result)
    #expect(paid.status == .paid)
  }

  @Test func expiredOrderPutsAvailableItemsBackInTheBag() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: base)
    let cartService = CartService(repository: InMemoryCartRepository(store: commerce))
    let service = OrderService(repository: InMemoryOrderRepository(store: commerce), cart: InMemoryCartRepository(store: commerce))
    let mask = try #require(CommerceSampleData.products.first { $0.id == "phys-mud-mask" })
    let pendant = try #require(CommerceSampleData.products.first { $0.id == "phys-sun-pendant" })
    try await cartService.add(mask, quantity: 2)
    try await cartService.add(pendant, quantity: 1)
    let result = try await service.placeOrder(cart: cartService.cart, shippingAddress: CommerceFixtures.address, idempotencyKey: "expire-1")
    #expect(commerce.cart(for: SampleData.traveler.id).isEmpty, "checkout clears the bag")

    // The server expires the order; meanwhile the pendant is delisted.
    let orderIndex = try #require(commerce.orders.firstIndex { $0.order.id == result.order.id })
    commerce.orders[orderIndex].order.status = .cancelled
    let pendantIndex = try #require(commerce.products.firstIndex { $0.id == pendant.id })
    commerce.products[pendantIndex].isActive = false

    await #expect(throws: CommerceError.invalid(reason: "This order expired. We've put the available items back in your bag.")) {
      try await service.completePayment(for: result)
    }
    let bag = commerce.cart(for: SampleData.traveler.id)
    #expect(bag.items.map(\.product.id) == [mask.id])
    #expect(bag.quantity(of: mask.id) == 2)
  }

  @Test func expiredOrderWithNothingAvailableSaysSo() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: base)
    let cartService = CartService(repository: InMemoryCartRepository(store: commerce))
    let service = OrderService(repository: InMemoryOrderRepository(store: commerce), cart: InMemoryCartRepository(store: commerce))
    let mask = try #require(CommerceSampleData.products.first { $0.id == "phys-mud-mask" })
    try await cartService.add(mask, quantity: 1)
    let result = try await service.placeOrder(cart: cartService.cart, shippingAddress: CommerceFixtures.address, idempotencyKey: "expire-2")
    let orderIndex = try #require(commerce.orders.firstIndex { $0.order.id == result.order.id })
    commerce.orders[orderIndex].order.status = .cancelled
    let maskIndex = try #require(commerce.products.firstIndex { $0.id == mask.id })
    commerce.products[maskIndex].isActive = false

    await #expect(throws: CommerceError.invalid(reason: "This order expired, and its items are no longer available.")) {
      try await service.completePayment(for: result)
    }
    #expect(commerce.cart(for: SampleData.traveler.id).isEmpty)
  }

  @Test func sameIdempotencyKeyReturnsSameOrder() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: base)
    let cartService = CartService(repository: InMemoryCartRepository(store: commerce))
    let service = OrderService(repository: InMemoryOrderRepository(store: commerce), cart: InMemoryCartRepository(store: commerce))
    try await cartService.add(CommerceSampleData.products.first { $0.id == "phys-mud-mask" }!, quantity: 2)
    let checkoutCart = cartService.cart

    let first = try await service.placeOrder(cart: checkoutCart, shippingAddress: CommerceFixtures.address, idempotencyKey: "retry-1")
    let retry = try await service.placeOrder(cart: checkoutCart, shippingAddress: CommerceFixtures.address, idempotencyKey: "retry-1")

    #expect(first.order.id == retry.order.id)
    #expect(first.order.shippingMinor == 2_500)
    #expect(commerce.orders.filter { $0.order.id == first.order.id }.count == 1)
    #expect(commerce.cart(for: SampleData.traveler.id).isEmpty)
  }
}

// MARK: - Seller Service

@MainActor
struct SellerServiceTests {

  final class SpyUploadRepository: UploadRepositoryProtocol {
    private(set) var uploads = 0
    func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String {
      uploads += 1
      return "https://cdn.dalil.app/\(uploads).jpg"
    }
  }

  private func makeService() -> (SellerService, SpyUploadRepository) {
    let base = SampleData.makeStore(signedIn: false)
    let commerce = CommerceSampleData.makeStore(base: base)
    base.currentUserId = CommerceSampleData.businessUser.id
    let uploads = SpyUploadRepository()
    return (SellerService(repository: InMemorySellerRepository(store: commerce), uploads: uploads), uploads)
  }

  private func draft(kind: ProductKind, category: ProductCategory, stock: Int? = 4) -> ProductDraft {
    ProductDraft(kind: kind, category: category, title: "Silver Khazneh Ring",
                 description: "Sterling silver ring with the Treasury's columns, hand-finished.",
                 priceMinor: 22_000, stock: stock, city: "Petra")
  }

  private let photo = ImageUpload(data: Data([0xFF, 0xD8]), contentType: .jpeg)

  @Test func rejectsDigitalListingsBeforeUploading() async {
    let (service, uploads) = makeService()

    await #expect(throws: CommerceError.digitalNotAllowedForSellers) {
      try await service.createProduct(draft(kind: .digital, category: .arTours, stock: nil), images: [photo])
    }
    #expect(uploads.uploads == 0)
    #expect(service.productIssues(draft(kind: .digital, category: .guides, stock: nil), imageCount: 1)[.kind] != nil)
  }

  @Test func flagsServerRulesClientSide() {
    let (service, _) = makeService()

    /// Digital-only categories, stock on experiences, unsupported currency, no photos.
    #expect(service.productIssues(draft(kind: .physical, category: .subscription), imageCount: 1)[.category] != nil)
    #expect(service.productIssues(draft(kind: .experience, category: .tours, stock: 5), imageCount: 1)[.stock] != nil)
    var gbp = draft(kind: .physical, category: .crafts)
    gbp.currency = "GBP"
    #expect(service.productIssues(gbp, imageCount: 1)[.price] != nil)
    #expect(service.productIssues(draft(kind: .physical, category: .crafts), imageCount: 0)[.photos] != nil)
    #expect(service.productIssues(draft(kind: .physical, category: .crafts), imageCount: 1).isEmpty)
  }

  @Test func createsListingWithUploadedPhotos() async throws {
    let (service, uploads) = makeService()

    let product = try await service.createProduct(draft(kind: .physical, category: .crafts), images: [photo, photo])

    #expect(uploads.uploads == 2)
    #expect(product.imageURLs == ["https://cdn.dalil.app/1.jpg", "https://cdn.dalil.app/2.jpg"])
    #expect(product.seller?.id == CommerceSampleData.silverHouse.id)
    let mine = try await service.myProducts(cursor: nil)
    #expect(mine.items.contains { $0.id == product.id })
  }

  @Test func sellerOrderTransitions() async throws {
    let (service, _) = makeService()
    let toShip = try #require(try await service.orders(status: .paid, cursor: nil).items.first)

    let shipped = try await service.updateOrder(toShip, to: .shipped, trackingNumber: " JO-42 ")
    #expect(shipped.status == .shipped)
    #expect(shipped.trackingNumber == "JO-42")
    await #expect(throws: CommerceError.self) {
      try await service.updateOrder(shipped, to: .cancelled, trackingNumber: nil)
    }
  }
}

// MARK: - Purchase Service

@MainActor
struct PurchaseServiceTests {

  final class FlakyEntitlementRepository: EntitlementRepositoryProtocol {
    var shouldFail = true
    func submitAppleTransaction(signedTransaction: String) async throws -> [Entitlement] {
      if shouldFail { throw DataError.network }
      guard let payload = JWSPayload(jws: signedTransaction) else { throw DataError.decoding }
      return [Entitlement(productId: "dig-petra-ar", appStoreProductId: payload.productId,
                          originalTransactionId: payload.originalTransactionId, purchasedAt: .now, expiresAt: nil)]
    }
    func list() async throws -> [Entitlement] { [] }
  }

  /// Hands out a transaction whose `finish` is observable.
  final class CountingAppStore: AppStoreClientProtocol {
    let finished = Counter()
    func products(for ids: [String]) async throws -> [AppStoreProductInfo] { [] }
    func purchase(appStoreProductId: String, appAccountToken: UUID?) async throws -> AppStorePurchaseResult {
      let counter = finished
      return .success(PreviewAppStoreClient.transaction(for: appStoreProductId) { counter.increment() })
    }
    func transactionUpdates() -> AsyncStream<AppStoreTransaction> { AsyncStream { _ in } }
    func unfinishedTransactions() async -> [AppStoreTransaction] { [] }
    func sync() async throws {}
  }

  private let petraTour = CommerceSampleData.products.first { $0.id == "dig-petra-ar" }!

  @Test func finishesOnlyAfterTheServerGrants() async throws {
    let appStore = CountingAppStore()
    let entitlements = FlakyEntitlementRepository()
    let service = PurchaseService(appStore: appStore, entitlements: entitlements)

    await #expect(throws: DataError.network) {
      try await service.purchase(petraTour, accountId: nil)
    }
    #expect(appStore.finished.count == 0)
    #expect(!service.isOwned(petraTour))

    entitlements.shouldFail = false
    let outcome = try await service.purchase(petraTour, accountId: "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10")
    #expect(outcome == .purchased)
    #expect(appStore.finished.count == 1)
    #expect(service.isOwned(petraTour))
  }

  @Test func inMemoryGrantReadsTheJWSPayload() async throws {
    let base = SampleData.makeStore(signedIn: true)
    let commerce = CommerceSampleData.makeStore(base: base)
    let service = PurchaseService(appStore: PreviewAppStoreClient(), entitlements: InMemoryEntitlementRepository(store: commerce))

    #expect(try await service.purchase(petraTour, accountId: nil) == .purchased)
    #expect(service.ownedProductIds.contains("dig-petra-ar"))
    let product = try await InMemoryStoreRepository(store: commerce).product(id: "dig-petra-ar")
    #expect(product.isOwned)
  }
}
