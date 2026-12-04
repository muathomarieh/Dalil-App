//
//  InMemoryCommerceRepositories.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// In-memory §7 Store repositories over `InMemoryCommerceStore`. They mirror the server's rules
// (digital never in the cart, stock limits, idempotent checkout, seller-only endpoints) so previews,
// tests and the offline fallback behave like production.

// MARK: - Store Repository
final class InMemoryStoreRepository: StoreRepositoryProtocol {

  /// Server returns at most 10 items per home section.
  private static let sectionLimit = 10
  private let store: InMemoryCommerceStore

  init(store: InMemoryCommerceStore) {
    self.store = store
  }

  /// The in-memory store always "accepts" (simulated) payments.
  func config() async throws -> StoreConfig {
    .default
  }

  func home() async throws -> StoreHome {
    let active = store.products.filter(\.isActive).map(store.view(of:))
    let byRating = active.sorted { ($0.rating, $0.reviewCount) > ($1.rating, $1.reviewCount) }
    let featured = CommerceSampleData.featuredProductIds.compactMap { id in active.first { $0.id == id } }
    return StoreHome(
      featured: Array((featured.isEmpty ? byRating : featured).filter { !$0.isDigital }.prefix(Self.sectionLimit)),
      digital: Array(active.filter { $0.kind == .digital }.prefix(Self.sectionLimit)),
      experiences: Array(byRating.filter { $0.kind == .experience }.prefix(Self.sectionLimit)),
      souvenirs: Array(active.filter { $0.kind == .physical }.sorted { $0.createdAt > $1.createdAt }.prefix(Self.sectionLimit)),
      topSellers: Array(store.sellers.sorted { $0.rating * Double($0.reviewCount) > $1.rating * Double($1.reviewCount) }.prefix(6))
    )
  }

  func products(_ query: ProductQuery, cursor: String?, limit: Int) async throws -> Page<Product> {
    var products = store.products.filter(\.isActive)
    if let kind = query.kind { products = products.filter { $0.kind == kind } }
    if let category = query.category { products = products.filter { $0.category == category } }
    if let sellerId = query.sellerId { products = products.filter { $0.seller?.id == sellerId } }
    if let city = query.city { products = products.filter { $0.city?.localizedCaseInsensitiveCompare(city) == .orderedSame } }
    if let text = query.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
      products = products.filter {
        $0.title.localizedCaseInsensitiveContains(text) ||
        $0.description.localizedCaseInsensitiveContains(text) ||
        ($0.city?.localizedCaseInsensitiveContains(text) ?? false) ||
        ($0.seller?.storeName.localizedCaseInsensitiveContains(text) ?? false)
      }
    }
    switch query.sort {
    case .newest: products.sort { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
    case .priceAsc: products.sort { ($0.priceMinor, $0.id) < ($1.priceMinor, $1.id) }
    case .priceDesc: products.sort { ($0.priceMinor, $0.id) > ($1.priceMinor, $1.id) }
    case .rating: products.sort { ($0.rating, $0.reviewCount) > ($1.rating, $1.reviewCount) }
    }
    return InMemoryStore.paginate(products.map(store.view(of:)), cursor: cursor, limit: limit)
  }

  func product(id: String) async throws -> Product {
    guard let product = store.products.first(where: { $0.id == id }) else { throw DataError.notFound }
    return store.view(of: product)
  }

  func seller(id: String) async throws -> SellerProfile {
    guard let seller = store.sellers.first(where: { $0.id == id }) else { throw DataError.notFound }
    return seller
  }
}

// MARK: - Seller Repository
final class InMemorySellerRepository: SellerRepositoryProtocol {

  private let store: InMemoryCommerceStore

  init(store: InMemoryCommerceStore) {
    self.store = store
  }

  func myProfile() async throws -> SellerProfile {
    try store.requireSeller()
  }

  func upsertProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile {
    let user = try store.requireUser()
    guard user.userType == .Business else { throw DataError.forbidden }

    if let index = store.sellers.firstIndex(where: { $0.userId == user.id }) {
      store.sellers[index].storeName = draft.storeName
      store.sellers[index].bio = draft.bio
      store.sellers[index].logoURL = draft.logoURL ?? store.sellers[index].logoURL
      store.sellers[index].coverURL = draft.coverURL ?? store.sellers[index].coverURL
      store.sellers[index].city = draft.city
      return store.sellers[index]
    }
    let seller = SellerProfile(
      id: UUID().uuidString.lowercased(), userId: user.id, storeName: draft.storeName, bio: draft.bio,
      logoURL: draft.logoURL, coverURL: draft.coverURL, city: draft.city, rating: 0, reviewCount: 0,
      isVerified: false, productCount: 0, createdAt: Date()
    )
    store.sellers.append(seller)
    return seller
  }

  func myProducts(cursor: String?, limit: Int) async throws -> Page<Product> {
    let seller = try store.requireSeller()
    let products = store.products
      .filter { $0.seller?.id == seller.id }
      .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
      .map(store.view(of:))
    return InMemoryStore.paginate(products, cursor: cursor, limit: limit)
  }

  func createProduct(_ draft: ProductDraft) async throws -> Product {
    let seller = try store.requireSeller()
    guard draft.kind != .digital else {
      throw DataError.validation(reason: String(localized: "Digital items are sold by Dalil only."))
    }
    let now = Date()
    let product = Product(
      id: UUID().uuidString.lowercased(), kind: draft.kind, category: draft.category, title: draft.title,
      description: draft.description, priceMinor: draft.priceMinor, currency: draft.currency,
      imageURLs: draft.imageURLs, seller: seller.summary, stock: draft.stock, appStoreProductId: nil,
      placeId: draft.placeId, city: draft.city, rating: 0, reviewCount: 0, isActive: true, isOwned: false,
      createdAt: now, updatedAt: now
    )
    store.products.append(product)
    store.refreshProductCount(sellerId: seller.id)
    return product
  }

  func updateProduct(id: String, _ update: ProductUpdate) async throws -> Product {
    let index = try ownedProductIndex(id: id)
    if update.kind == .digital {
      throw DataError.validation(reason: String(localized: "Digital items are sold by Dalil only."))
    }
    var product = store.products[index]
    if let kind = update.kind { product.kind = kind }
    if let category = update.category { product.category = category }
    if let title = update.title { product.title = title }
    if let description = update.description { product.description = description }
    if let priceMinor = update.priceMinor { product.priceMinor = priceMinor }
    if let currency = update.currency { product.currency = currency }
    if let imageURLs = update.imageURLs { product.imageURLs = imageURLs }
    if let stock = update.stock { product.stock = stock }
    if let placeId = update.placeId { product.placeId = placeId }
    if let city = update.city { product.city = city }
    if let isActive = update.isActive { product.isActive = isActive }
    product.updatedAt = Date()
    store.products[index] = product
    if let sellerId = product.seller?.id { store.refreshProductCount(sellerId: sellerId) }
    return store.view(of: product)
  }

  func deleteProduct(id: String) async throws {
    let index = try ownedProductIndex(id: id)
    store.products[index].isActive = false
    store.products[index].updatedAt = Date()
    if let sellerId = store.products[index].seller?.id { store.refreshProductCount(sellerId: sellerId) }
  }

  func orders(status: OrderStatus?, cursor: String?, limit: Int) async throws -> Page<SellerOrder> {
    let seller = try store.requireSeller()
    let orders = store.sellerOrders
      .filter { order in order.items.contains { $0.sellerId == seller.id } && (status == nil || order.status == status) }
      .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
    return InMemoryStore.paginate(orders, cursor: cursor, limit: limit)
  }

  func updateOrder(orderId: String, _ update: SellerOrderUpdate) async throws -> SellerOrder {
    let seller = try store.requireSeller()
    guard let index = store.sellerOrders.firstIndex(where: { $0.orderId == orderId && $0.items.first?.sellerId == seller.id }) else {
      throw DataError.notFound
    }
    var order = store.sellerOrders[index]
    guard order.allowedTransitions.contains(update.status) else {
      throw DataError.validation(reason: String(localized: "This order can't be marked \(update.status.title.lowercased())."))
    }
    if update.status == .cancelled {
      restock(order.items)
      /// Like the dev `mock` provider: a cancelled paid slice is refunded immediately.
      if order.status == .paid { order.refundStatus = .refunded }
    }
    order.status = update.status
    if let tracking = update.trackingNumber?.trimmingCharacters(in: .whitespacesAndNewlines), !tracking.isEmpty {
      order.trackingNumber = tracking
    }
    order.updatedAt = Date()
    store.sellerOrders[index] = order
    store.syncOrderStatus(orderId: orderId)
    return order
  }

  /// Same rules as `GET /me/seller/stats`: current calendar month, paid / shipped / delivered slices.
  func stats() async throws -> SellerStats {
    let seller = try store.requireSeller()
    let products = store.products.filter { $0.seller?.id == seller.id }
    let orders = store.sellerOrders.filter { order in order.items.contains { $0.sellerId == seller.id } }
    let monthStart = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .distantPast
    let earning: Set<OrderStatus> = [.paid, .shipped, .delivered]
    let revenueMinor = orders
      .filter { $0.createdAt >= monthStart && earning.contains($0.status) }
      .reduce(0) { $0 + $1.subtotalMinor }
    return SellerStats(
      activeProducts: products.filter(\.isActive).count,
      inactiveProducts: products.filter { !$0.isActive }.count,
      openOrders: orders.filter(\.isOpen).count,
      revenueThisMonth: Money(minorUnits: revenueMinor, currency: orders.first?.currency ?? Money.defaultCurrency)
    )
  }

  // MARK: - Helpers
  private func ownedProductIndex(id: String) throws -> Int {
    let seller = try store.requireSeller()
    guard let index = store.products.firstIndex(where: { $0.id == id }) else { throw DataError.notFound }
    guard store.products[index].seller?.id == seller.id else { throw DataError.forbidden }
    return index
  }

  private func restock(_ items: [OrderItem]) {
    for item in items {
      guard let productId = item.productId,
            let index = store.products.firstIndex(where: { $0.id == productId }),
            let stock = store.products[index].stock else { continue }
      store.products[index].stock = stock + item.quantity
    }
  }
}

// MARK: - Cart Repository
final class InMemoryCartRepository: CartRepositoryProtocol {

  private let store: InMemoryCommerceStore

  init(store: InMemoryCommerceStore) {
    self.store = store
  }

  func cart() async throws -> Cart {
    let user = try store.requireUser()
    return store.cart(for: user.id)
  }

  func setQuantity(_ quantity: Int, productId: String) async throws -> Cart {
    let user = try store.requireUser()
    guard let product = store.products.first(where: { $0.id == productId }) else { throw DataError.notFound }
    guard quantity >= 0 else { throw DataError.validation(reason: String(localized: "Quantity can't be negative.")) }

    var lines = store.carts[user.id] ?? []
    if quantity == 0 {
      lines.removeAll { $0.productId == productId }
    } else {
      guard product.kind != .digital else {
        throw DataError.validation(reason: String(localized: "Digital items are purchased through the App Store."))
      }
      guard product.isActive else { throw DataError.validation(reason: String(localized: "This item is no longer available.")) }
      if let stock = product.stock, quantity > stock {
        throw DataError.validation(reason: stock == 0 ? String(localized: "This item is sold out.") : String(localized: "Only \(stock) left in stock."))
      }
      if let currency = lines.first.flatMap({ line in store.products.first { $0.id == line.productId }?.currency }),
         currency != product.currency {
        throw DataError.validation(reason: String(localized: "Your cart can only hold items priced in \(currency)."))
      }
      if let index = lines.firstIndex(where: { $0.productId == productId }) {
        lines[index].quantity = quantity
      } else {
        lines.append(InMemoryCommerceStore.CartLine(productId: productId, quantity: quantity))
      }
    }
    store.carts[user.id] = lines
    return store.cart(for: user.id)
  }

  func clear() async throws {
    let user = try store.requireUser()
    store.carts[user.id] = []
  }
}

// MARK: - Order Repository
final class InMemoryOrderRepository: OrderRepositoryProtocol {

  private let store: InMemoryCommerceStore

  init(store: InMemoryCommerceStore) {
    self.store = store
  }

  func create(shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult {
    let user = try store.requireUser()
    let key = "\(user.id)|\(idempotencyKey)"
    if let previous = store.checkouts[key] { return previous }

    let cart = store.cart(for: user.id)
    guard !cart.isEmpty else { throw DataError.validation(reason: String(localized: "Your cart is empty.")) }
    if cart.containsPhysicalItems && shippingAddress == nil {
      throw DataError.validation(reason: String(localized: "A shipping address is required for physical items."))
    }
    for item in cart.items {
      if let stock = item.product.stock, item.quantity > stock {
        throw DataError.validation(reason: String(localized: "Only \(stock) of \(item.product.title) left in stock."))
      }
    }

    /// Snapshot prices and reserve stock in one step, like the server's transaction.
    for item in cart.items {
      if let index = store.products.firstIndex(where: { $0.id == item.product.id }), let stock = store.products[index].stock {
        store.products[index].stock = stock - item.quantity
      }
    }
    let now = Date()
    let orderId = UUID().uuidString.lowercased()
    let items = cart.items.map {
      OrderItem(
        productId: $0.product.id, title: $0.product.title, imageURL: $0.product.coverImage,
        unitPriceMinor: $0.product.priceMinor, quantity: $0.quantity, sellerId: $0.product.seller?.id
      )
    }
    /// Flat fee per seller that ships physical goods; experiences ship nothing.
    let shippingSellers = Set(cart.items.filter { $0.product.kind == .physical }.map { $0.product.seller?.id ?? "" })
    let shipping = store.shippingFlatMinor * shippingSellers.count
    let order = Order(
      id: orderId, items: items, subtotalMinor: cart.subtotalMinor, shippingMinor: shipping,
      totalMinor: cart.subtotalMinor + shipping, currency: cart.currency, status: .pendingPayment,
      shippingAddress: cart.containsPhysicalItems ? shippingAddress : nil, createdAt: now, updatedAt: now
    )
    store.orders.append(InMemoryCommerceStore.StoredOrder(buyerId: user.id, order: order))

    for sellerItems in Dictionary(grouping: items, by: { $0.sellerId ?? "" }).values {
      let needsShipping = sellerItems.contains { item in store.products.first { $0.id == item.productId }?.kind == .physical }
      store.sellerOrders.append(SellerOrder(
        id: UUID().uuidString.lowercased(), orderId: orderId, buyer: user.summary, items: sellerItems,
        subtotalMinor: sellerItems.reduce(0) { $0 + $1.unitPriceMinor * $1.quantity }, currency: order.currency,
        status: .pendingPayment, shippingAddress: needsShipping ? shippingAddress : nil, trackingNumber: nil,
        createdAt: now, updatedAt: now
      ))
    }
    store.carts[user.id] = []

    let result = CheckoutResult(
      order: order,
      payment: Payment(provider: "mock", status: .requiresAction, clientSecret: "mock_\(orderId)", redirectURL: nil)
    )
    store.checkouts[key] = result
    return result
  }

  func list(cursor: String?, limit: Int) async throws -> Page<Order> {
    let user = try store.requireUser()
    let orders = store.orders
      .filter { $0.buyerId == user.id }
      .map(\.order)
      .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
    return InMemoryStore.paginate(orders, cursor: cursor, limit: limit)
  }

  func get(id: String) async throws -> Order {
    let user = try store.requireUser()
    guard let stored = store.orders.first(where: { $0.order.id == id }) else { throw DataError.notFound }
    guard stored.buyerId == user.id else { throw DataError.forbidden }
    return stored.order
  }

  /// The dev `mock` provider marks the order paid immediately.
  func confirmPayment(orderId: String, providerReference: String?) async throws -> Order {
    let user = try store.requireUser()
    guard let index = store.orders.firstIndex(where: { $0.order.id == orderId }) else { throw DataError.notFound }
    guard store.orders[index].buyerId == user.id else { throw DataError.forbidden }
    /// Like the server: a cancelled (e.g. expired) or refunded order can no longer be paid.
    guard !store.orders[index].order.status.isCancelledOrRefunded else { throw DataError.conflict }

    if store.orders[index].order.status == .pendingPayment {
      store.orders[index].order.status = .paid
      store.orders[index].order.updatedAt = Date()
      for sellerIndex in store.sellerOrders.indices where store.sellerOrders[sellerIndex].orderId == orderId {
        store.sellerOrders[sellerIndex].status = .paid
        store.sellerOrders[sellerIndex].updatedAt = Date()
      }
    }
    return store.orders[index].order
  }
}

// MARK: - Entitlement Repository
/// Reads the (unverified) payload of the StoreKit JWS to find the product. The real server verifies
/// the signature chain against Apple's root CA before granting.
final class InMemoryEntitlementRepository: EntitlementRepositoryProtocol {

  private let store: InMemoryCommerceStore

  init(store: InMemoryCommerceStore) {
    self.store = store
  }

  func submitAppleTransaction(signedTransaction: String) async throws -> [Entitlement] {
    let user = try store.requireUser()
    guard let payload = JWSPayload(jws: signedTransaction) else {
      throw DataError.validation(reason: String(localized: "The App Store receipt couldn't be read."))
    }
    guard let product = store.products.first(where: { $0.appStoreProductId == payload.productId }) else {
      throw DataError.validation(reason: String(localized: "Unknown App Store product."))
    }

    var owned = store.entitlements[user.id] ?? []
    owned.removeAll { $0.originalTransactionId == payload.originalTransactionId }
    owned.append(Entitlement(
      productId: product.id,
      appStoreProductId: payload.productId,
      originalTransactionId: payload.originalTransactionId,
      purchasedAt: payload.purchaseDate ?? Date(),
      expiresAt: payload.expiresDate
    ))
    store.entitlements[user.id] = owned
    return owned
  }

  func list() async throws -> [Entitlement] {
    let user = try store.requireUser()
    return store.entitlements[user.id] ?? []
  }
}

/// The fields we need from a StoreKit 2 `JWSTransaction` payload.
nonisolated struct JWSPayload: Decodable, Sendable {
  let productId: String
  let originalTransactionId: String
  let purchaseDate: Date?
  let expiresDate: Date?

  private enum CodingKeys: String, CodingKey {
    case productId, originalTransactionId, purchaseDate, expiresDate
  }

  init?(jws: String) {
    let segments = jws.split(separator: ".")
    guard segments.count == 3 else { return nil }
    var base64 = segments[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
    guard let data = Data(base64Encoded: base64) else { return nil }

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .millisecondsSince1970
    guard let payload = try? decoder.decode(JWSPayload.self, from: data) else { return nil }
    self = payload
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    productId = try container.decode(String.self, forKey: .productId)
    /// StoreKit encodes transaction ids as strings; tolerate numbers too.
    if let id = try? container.decode(String.self, forKey: .originalTransactionId) {
      originalTransactionId = id
    } else {
      originalTransactionId = String(try container.decode(UInt64.self, forKey: .originalTransactionId))
    }
    purchaseDate = try container.decodeIfPresent(Date.self, forKey: .purchaseDate)
    expiresDate = try container.decodeIfPresent(Date.self, forKey: .expiresDate)
  }
}
