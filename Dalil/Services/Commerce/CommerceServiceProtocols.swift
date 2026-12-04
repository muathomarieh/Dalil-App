//
//  CommerceServiceProtocols.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// Business logic for docs/API.md §7 Store. ViewModels depend on these protocols only.

// MARK: - Store Service Protocol
protocol StoreServiceProtocol: Sendable {
  /// Whether checkout is available (`false` while the server has no payment provider).
  func config() async throws -> StoreConfig
  func home() async throws -> StoreHome
  /// Browse / search / filter / sort, one page at a time.
  func browse(_ query: ProductQuery, cursor: String?) async throws -> Page<Product>
  func product(id: String) async throws -> Product
  func seller(id: String) async throws -> SellerProfile
}

// MARK: - Cart Service Protocol
/// Shared, observable cart state. Mutations apply optimistically and roll back if the server refuses.
protocol CartServiceProtocol: AnyObject, Sendable {
  var cart: Cart { get }
  /// Total quantity, for the cart badge.
  var itemCount: Int { get }
  var isLoaded: Bool { get }

  func refresh() async throws
  /// Sets one line's quantity (0 removes it).
  func setQuantity(_ quantity: Int, for product: Product) async throws
  /// Adds `quantity` on top of what's already in the cart, capped by stock.
  func add(_ product: Product, quantity: Int) async throws
  /// Local cleanup after checkout or sign-out (the server already cleared or owns the cart).
  func reset()
}

// MARK: - Order Service Protocol
protocol OrderServiceProtocol: Sendable {
  /// Field problems in `address`, empty when it's valid.
  func addressIssues(_ address: Address) -> [AddressField: String]
  /// Places the order. Requires a valid address when the cart has physical goods.
  func placeOrder(cart: Cart, shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult
  /// Completes payment for a placed order (dev `mock` provider confirms immediately).
  func completePayment(for result: CheckoutResult) async throws -> Order
  func orders(cursor: String?) async throws -> Page<Order>
  func order(id: String) async throws -> Order
}

// MARK: - Seller Service Protocol
protocol SellerServiceProtocol: Sendable {
  /// The caller's storefront, or `nil` if they haven't created one yet.
  func myProfile() async throws -> SellerProfile?
  func saveProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile
  func profileIssues(_ draft: SellerProfileDraft) -> [SellerProfileField: String]

  func myProducts(cursor: String?) async throws -> Page<Product>
  /// Field problems in a listing, empty when it's valid. `imageCount` includes kept and new photos.
  func productIssues(_ draft: ProductDraft, imageCount: Int) -> [ProductField: String]
  /// Validates, uploads `images`, then creates the listing.
  func createProduct(_ draft: ProductDraft, images: [ImageUpload]) async throws -> Product
  /// Validates, uploads `newImages`, then saves `draft` with `keptImageURLs` + the new URLs.
  func updateProduct(id: String, _ draft: ProductDraft, keptImageURLs: [String], newImages: [ImageUpload]) async throws -> Product
  func setActive(_ isActive: Bool, productId: String) async throws -> Product

  func orders(status: OrderStatus?, cursor: String?) async throws -> Page<SellerOrder>
  func updateOrder(_ order: SellerOrder, to status: OrderStatus, trackingNumber: String?) async throws -> SellerOrder
  /// Dashboard numbers for the current month.
  func stats() async throws -> SellerStats
}

// MARK: - Purchase Service Protocol
/// Dalil digital items via StoreKit 2. Exposes our own types only.
protocol PurchaseServiceProtocol: AnyObject, Sendable {
  /// Dalil `Product.id`s the user owns, from server-granted entitlements.
  var ownedProductIds: Set<String> { get }

  /// Starts listening to App Store transaction updates (call once at launch).
  func start()
  /// Reloads entitlements from the server and retries any unfinished transactions.
  func refreshEntitlements() async
  /// Localized App Store details, keyed by `appStoreProductId`. Missing entries aren't available.
  func storeInfo(for products: [Product]) async -> [String: AppStoreProductInfo]
  /// `accountId` (the signed-in user's id) becomes the App Store `appAccountToken` when it's a UUID,
  /// so the server can tie the transaction to this account.
  func purchase(_ product: Product, accountId: String?) async throws -> PurchaseOutcome
  /// Re-syncs with the App Store, then grants anything found.
  func restorePurchases() async throws
  /// Local cleanup on sign-out.
  func reset()
}

extension PurchaseServiceProtocol {
  func isOwned(_ product: Product) -> Bool {
    product.isOwned || ownedProductIds.contains(product.id)
  }
}

// MARK: - Form Fields

nonisolated enum AddressField: String, CaseIterable, Hashable, Sendable {
  case fullName, phone, line1, city, country
}

nonisolated enum ProductField: String, CaseIterable, Hashable, Sendable {
  case kind, category, title, description, price, stock, photos
}

nonisolated enum SellerProfileField: String, CaseIterable, Hashable, Sendable {
  case storeName, bio, city
}

// MARK: - Commerce Errors
/// Store failures with user-facing messages; everything else surfaces as `DataError`.
nonisolated enum CommerceError: LocalizedError, Equatable, Sendable {
  case digitalNotInCart
  case digitalNotAllowedForSellers
  case addressRequired
  case invalid(reason: String)
  case emptyCart
  case paymentFailed
  case productUnavailable
  case purchaseNotVerified

  var errorDescription: String? {
    switch self {
    case .digitalNotInCart:
      return String(localized: "Digital items are bought through the App Store, not the cart.")
    case .digitalNotAllowedForSellers:
      return String(localized: "Digital items are sold by Dalil only. List a physical item or an experience.")
    case .addressRequired:
      return String(localized: "Add a shipping address for the physical items in your cart.")
    case .invalid(let reason):
      return reason
    case .emptyCart:
      return String(localized: "Your cart is empty.")
    case .paymentFailed:
      return String(localized: "The payment didn't go through. You haven't been charged.")
    case .productUnavailable:
      return String(localized: "This item isn't available in the App Store right now. Please try again later.")
    case .purchaseNotVerified:
      return String(localized: "We couldn't verify this purchase with the App Store.")
    }
  }
}
