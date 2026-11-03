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

  // MARK: - Init
  init(repository: OrderRepositoryProtocol) {
    self.repository = repository
  }

  // MARK: - Validation

  func addressIssues(_ address: Address) -> [AddressField: String] {
    var issues: [AddressField: String] = [:]
    if address.fullName.trimmed.count < 2 {
      issues[.fullName] = "Enter the recipient's full name."
    }
    let digits = address.phone.filter(\.isNumber)
    if digits.count < 7 || digits.count > 15 {
      issues[.phone] = "Enter a phone number the courier can call."
    }
    if address.line1.trimmed.count < 3 {
      issues[.line1] = "Enter a street address."
    }
    if address.city.trimmed.isEmpty {
      issues[.city] = "Choose a city."
    }
    let country = address.country.trimmed
    if country.count != 2 || !country.allSatisfy(\.isLetter) {
      issues[.country] = "Choose a country."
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
        throw CommerceError.invalid(reason: "This order was cancelled, so it can't be paid. Your bag is still saved.")
      }
    }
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
