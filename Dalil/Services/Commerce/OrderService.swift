//
//  OrderService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Checkout and order history for physical goods and experiences (external payment provider, never IAP).
final class OrderService: OrderServiceProtocol {

  // MARK: - Dependencies
  private let repository: OrderRepositoryProtocol
  private let cart: CartRepositoryProtocol

  // MARK: - Init
  init(repository: OrderRepositoryProtocol, cart: CartRepositoryProtocol) {
    self.repository = repository
    self.cart = cart
  }

  // MARK: - Validation

  func addressIssues(_ address: Address) -> [AddressField: String] {
    var issues: [AddressField: String] = [:]
    if address.fullName.trimmed.count < 2 {
      issues[.fullName] = String(localized: "Enter the recipient's full name.")
    }
    let digits = address.phone.filter(\.isNumber)
    if digits.count < 7 || digits.count > 15 {
      issues[.phone] = String(localized: "Enter a phone number the courier can call.")
    }
    if address.line1.trimmed.count < 3 {
      issues[.line1] = String(localized: "Enter a street address.")
    }
    if address.city.trimmed.isEmpty {
      issues[.city] = String(localized: "Choose a city.")
    }
    let country = address.country.trimmed
    if country.count != 2 || !country.allSatisfy(\.isLetter) {
      issues[.country] = String(localized: "Choose a country.")
    }
    return issues
  }

  // MARK: - Checkout

  func placeOrder(cart: Cart, shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult {
    guard !cart.isEmpty else { throw CommerceError.emptyCart }
    guard !cart.items.contains(where: { $0.product.isDigital }) else { throw CommerceError.digitalNotInCart }

    var address: Address?
    if cart.containsPhysicalItems {
      guard let shippingAddress else { throw CommerceError.addressRequired }
      if let issue = addressIssues(shippingAddress).sorted(by: { $0.key.rawValue < $1.key.rawValue }).first {
        throw CommerceError.invalid(reason: issue.value)
      }
      address = shippingAddress.normalized
    }
    return try await repository.create(shippingAddress: address, idempotencyKey: idempotencyKey)
  }

  func completePayment(for result: CheckoutResult) async throws -> Order {
    switch result.payment.status {
    case .succeeded:
      return result.order
    case .failed:
      throw CommerceError.paymentFailed
    case .requiresAction:
      // TODO: - Phase 3: hand `clientSecret` / `redirectURL` to the real provider's SDK (Tap / HyperPay / PayTabs).
      do {
        return try await repository.confirmPayment(orderId: result.order.id, providerReference: nil)
      } catch DataError.conflict {
        /// The order expired or was cancelled. Checkout emptied the bag, so put its items back.
        let restored = await restoreToCart(result.order)
        throw CommerceError.invalid(reason: restored > 0
          ? String(localized: "This order expired. We've put the available items back in your bag.")
          : String(localized: "This order expired, and its items are no longer available."))
      }
    }
  }

  /// Best effort: adds each line of `order` back on top of the current bag, skipping items that are
  /// gone, inactive, sold out or otherwise refused. Returns how many lines were restored.
  private func restoreToCart(_ order: Order) async -> Int {
    var current = (try? await cart.cart()) ?? .empty
    var restored = 0
    for item in order.items {
      guard let productId = item.productId else { continue }
      let quantity = current.quantity(of: productId) + item.quantity
      guard let updated = try? await cart.setQuantity(quantity, productId: productId) else { continue }
      current = updated
      restored += 1
    }
    return restored
  }

  // MARK: - History
  func orders(cursor: String?) async throws -> Page<Order> {
    try await repository.list(cursor: cursor, limit: Page<Order>.defaultLimit)
  }

  func order(id: String) async throws -> Order {
    try await repository.get(id: id)
  }
}

// MARK: - Helpers

private extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private extension Address {
  /// Trimmed fields, empty optionals dropped, country upper-cased.
  var normalized: Address {
    func clean(_ value: String?) -> String? {
      let value = value?.trimmed
      return value?.isEmpty == true ? nil : value
    }
    return Address(
      fullName: fullName.trimmed, phone: phone.trimmed, line1: line1.trimmed, line2: clean(line2),
      city: city.trimmed, country: country.trimmed.uppercased(), postalCode: clean(postalCode)
    )
  }
}
