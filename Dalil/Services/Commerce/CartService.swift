//
//  CartService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

/// The one shared cart. Changes show instantly (optimistic) and the server's cart replaces them
/// when the request returns; a refused change rolls back to the previous cart.
@Observable
final class CartService: CartServiceProtocol {

  // MARK: - Properties
  private(set) var cart: Cart = .empty
  private(set) var isLoaded = false

  var itemCount: Int { cart.itemCount }

  // MARK: - Dependencies
  @ObservationIgnored private let repository: CartRepositoryProtocol

  // MARK: - Private Properties
  /// Bumped on every mutation so only the latest response is applied.
  @ObservationIgnored private var generation = 0

  // MARK: - Init
  init(repository: CartRepositoryProtocol) {
    self.repository = repository
  }

  // MARK: - Actions
  func refresh() async throws {
    generation += 1
    let token = generation
    let serverCart = try await repository.cart()
    guard token == generation else { return }
    cart = serverCart
    isLoaded = true
  }

  func setQuantity(_ quantity: Int, for product: Product) async throws {
    guard product.isCartEligible else { throw CommerceError.digitalNotInCart }
    let quantity = max(0, min(quantity, product.maxOrderQuantity))

    let snapshot = cart
    generation += 1
    let token = generation
    cart = cart.settingQuantity(quantity, for: product)

    do {
      let serverCart = try await repository.setQuantity(quantity, productId: product.id)
      if token == generation {
        cart = serverCart
        isLoaded = true
      }
    } catch {
      if token == generation {
        cart = snapshot
      } else {
        /// A newer change is in flight on top of this one; let the server decide the truth.
        try? await refresh()
      }
      throw error
    }
  }

  func add(_ product: Product, quantity: Int = 1) async throws {
    let current = cart.quantity(of: product.id)
    let target = current + quantity
    if target > product.maxOrderQuantity {
      throw CommerceError.invalid(reason: product.stock.map { String(localized: "Only \($0) available.") } ?? String(localized: "You can add up to \(Product.unlimitedQuantityCap)."))
    }
    try await setQuantity(target, for: product)
  }

  func reset() {
    generation += 1
    cart = .empty
    isLoaded = false
  }
}
