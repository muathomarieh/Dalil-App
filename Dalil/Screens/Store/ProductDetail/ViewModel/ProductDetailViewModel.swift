//
//  ProductDetailViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class ProductDetailViewModel {

  // MARK: - Properties
  let productId: String
  private(set) var product: Product?
  private(set) var isLoading = false
  private(set) var loadError: String?
  /// Name of the linked place, shown as the meeting point for experiences.
  private(set) var placeName: String?
  private(set) var storeInfo: AppStoreProductInfo?

  var quantity = 1
  private(set) var isAddingToCart = false
  private(set) var isPurchasing = false
  /// Bumped after a successful add / purchase; drives haptics and the confirmation animation.
  private(set) var addedToCartCount = 0
  private(set) var purchaseCount = 0
  var message: String?

  var cartCount: Int { cartService.itemCount }
  var quantityInCart: Int { cartService.cart.quantity(of: productId) }

  var isOwned: Bool {
    product.map(purchaseService.isOwned) ?? false
  }

  /// Price label for the purchase bar: App Store price for digital items, ours otherwise.
  var priceText: String {
    guard let product else { return "" }
    if product.isDigital, let storeInfo {
      return storeInfo.subscriptionPeriod.map { String(localized: "\(storeInfo.displayPrice) / \($0)") } ?? storeInfo.displayPrice
    }
    let base = product.price.formatted()
    return product.isSubscription ? String(localized: "\(base) / month") : base
  }

  var quantityRange: ClosedRange<Int> {
    1...max(1, (product?.maxOrderQuantity ?? 1) - quantityInCart)
  }

  var canAddToCart: Bool {
    guard let product else { return false }
    return product.isCartEligible && !product.isSoldOut && product.isActive && quantityInCart < product.maxOrderQuantity
  }

  // MARK: - Dependencies
  private let storeService: StoreServiceProtocol
  private let cartService: CartServiceProtocol
  private let purchaseService: PurchaseServiceProtocol
  private let placeService: PlaceServiceProtocol

  // MARK: - Init
  init(productId: String,
       storeService: StoreServiceProtocol,
       cartService: CartServiceProtocol,
       purchaseService: PurchaseServiceProtocol,
       placeService: PlaceServiceProtocol) {
    self.productId = productId
    self.storeService = storeService
    self.cartService = cartService
    self.purchaseService = purchaseService
    self.placeService = placeService
  }

  // MARK: - Load
  func load() async {
    if product == nil { isLoading = true }
    loadError = nil
    defer { isLoading = false }

    do {
      let product = try await storeService.product(id: productId)
      self.product = product
      if let placeId = product.placeId {
        placeName = try? await placeService.getPlace(id: placeId).name
      }
      if product.isDigital {
        storeInfo = await purchaseService.storeInfo(for: [product]).values.first
      }
    } catch is CancellationError {
      return
    } catch {
      loadError = error.localizedDescription
    }
  }

  // MARK: - Actions

  func addToCart() async {
    guard let product, canAddToCart else { return }
    isAddingToCart = true
    defer { isAddingToCart = false }
    do {
      try await cartService.add(product, quantity: min(quantity, quantityRange.upperBound))
      addedToCartCount += 1
      quantity = 1
    } catch {
      message = error.localizedDescription
    }
  }

  func purchase(accountId: String?) async {
    guard let product, product.isDigital, !isOwned else { return }
    isPurchasing = true
    defer { isPurchasing = false }
    do {
      switch try await purchaseService.purchase(product, accountId: accountId) {
      case .purchased:
        purchaseCount += 1
      case .pending:
        message = String(localized: "Your purchase is awaiting approval. We'll unlock it as soon as it's confirmed.")
      case .cancelled:
        break
      }
    } catch {
      message = error.localizedDescription
    }
  }
}
