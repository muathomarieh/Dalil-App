//
//  CartViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class CartViewModel {

  // MARK: - Properties
  private(set) var isLoading = false
  private(set) var loadError: String?
  var message: String?
  /// Bumped when a line is removed (haptic).
  private(set) var removalCount = 0

  var cart: Cart { cartService.cart }
  var groups: [CartSellerGroup] { cart.sellerGroups }
  var hasLoaded: Bool { cartService.isLoaded }
  /// `false` when the server has no payment provider yet: the CTA shows "Checkout coming soon".
  private(set) var isCheckoutEnabled = true

  // MARK: - Dependencies
  private let cartService: CartServiceProtocol
  private let storeService: StoreServiceProtocol?

  // MARK: - Init
  init(cartService: CartServiceProtocol, storeService: StoreServiceProtocol? = nil) {
    self.cartService = cartService
    self.storeService = storeService
  }

  // MARK: - Actions

  func load() async {
    if !cartService.isLoaded { isLoading = true }
    loadError = nil
    defer { isLoading = false }
    if let storeService, let config = try? await storeService.config() {
      isCheckoutEnabled = config.checkoutEnabled
    }
    do {
      try await cartService.refresh()
    } catch is CancellationError {
      return
    } catch {
      if cartService.isLoaded { message = error.localizedDescription } else { loadError = error.localizedDescription }
    }
  }

  func setQuantity(_ quantity: Int, for item: CartItem) async {
    do {
      try await cartService.setQuantity(quantity, for: item.product)
      if quantity == 0 { removalCount += 1 }
    } catch {
      message = error.localizedDescription
    }
  }

  func remove(_ item: CartItem) async {
    await setQuantity(0, for: item)
  }
}
