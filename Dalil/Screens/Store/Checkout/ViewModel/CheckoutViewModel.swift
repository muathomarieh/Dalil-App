//
//  CheckoutViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class CheckoutViewModel {

  enum Phase: Equatable {
    /// Address + review.
    case details
    /// Order placed (stock reserved, totals known); waiting for the buyer to pay.
    case payment(CheckoutResult)
    case confirmed(Order)
  }

  // MARK: - Properties
  private(set) var phase: Phase = .details
  private(set) var isWorking = false
  var address: Address
  /// Inline errors appear only after the first submit attempt.
  private(set) var showsValidation = false
  var errorMessage: String?

  /// The cart as it was when checkout started (the server clears it once the order is placed).
  private(set) var cart: Cart

  var requiresAddress: Bool { cart.containsPhysicalItems }

  var addressIssues: [AddressField: String] {
    showsValidation && requiresAddress ? orderService.addressIssues(address) : [:]
  }

  // MARK: - Dependencies
  private let cartService: CartServiceProtocol
  private let orderService: OrderServiceProtocol

  // MARK: - Private Properties
  /// One key per checkout attempt: retries after a network error never create a second order.
  private let idempotencyKey = UUID().uuidString.lowercased()

  // MARK: - Init
  init(cartService: CartServiceProtocol, orderService: OrderServiceProtocol, defaultFullName: String?) {
    self.cartService = cartService
    self.orderService = orderService
    self.cart = cartService.cart
    var address = Address.empty
    address.fullName = defaultFullName ?? ""
    address.city = "Amman"
    self.address = address
  }

  // MARK: - Actions

  func refreshCart() async {
    guard phase == .details else { return }
    try? await cartService.refresh()
    cart = cartService.cart
  }

  /// Step 1: validate and place the order.
  func placeOrder() async {
    showsValidation = true
    if requiresAddress && !orderService.addressIssues(address).isEmpty {
      errorMessage = String(localized: "Please check the highlighted fields.")
      return
    }
    isWorking = true
    defer { isWorking = false }
    do {
      let result = try await orderService.placeOrder(
        cart: cart,
        shippingAddress: requiresAddress ? address : nil,
        idempotencyKey: idempotencyKey
      )
      cartService.reset()
      phase = .payment(result)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  /// Step 2: pay for the placed order.
  func pay() async {
    guard case .payment(let result) = phase else { return }
    isWorking = true
    defer { isWorking = false }
    do {
      let order = try await orderService.completePayment(for: result)
      phase = .confirmed(order)
      try? await cartService.refresh()
    } catch {
      errorMessage = error.localizedDescription
      /// An expired order puts its items back in the bag; keep the badge in step.
      try? await cartService.refresh()
    }
  }
}
