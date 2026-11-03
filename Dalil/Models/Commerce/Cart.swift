//
//  Cart.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// The signed-in user's cart (`Cart` in docs/API.md §7.4). Physical goods and experiences only.
nonisolated struct Cart: Hashable, Sendable {
  var items: [CartItem]
  var subtotalMinor: Int
  var currency: String
  /// Total quantity across lines (drives the cart badge).
  var itemCount: Int

  static let empty = Cart(items: [], subtotalMinor: 0, currency: Money.defaultCurrency, itemCount: 0)

  // MARK: - Derived
  var subtotal: Money { Money(minorUnits: subtotalMinor, currency: currency) }
  var isEmpty: Bool { items.isEmpty }
  /// A shipping address is required at checkout when this is `true`.
  var containsPhysicalItems: Bool { items.contains { $0.product.kind == .physical } }

  func quantity(of productId: String) -> Int {
    items.first { $0.product.id == productId }?.quantity ?? 0
  }

  /// Lines grouped by seller, in first-added order.
  var sellerGroups: [CartSellerGroup] {
    var groups: [CartSellerGroup] = []
    for item in items {
      let sellerId = item.product.seller?.id ?? "dalil"
      if let index = groups.firstIndex(where: { $0.id == sellerId }) {
        groups[index].items.append(item)
      } else {
        groups.append(CartSellerGroup(id: sellerId, seller: item.product.seller, items: [item]))
      }
    }
    return groups
  }

  // MARK: - Local Updates

  /// The cart with `product` set to `quantity` (0 removes it), totals recomputed.
  /// Used for optimistic UI; the server's cart replaces it once the request succeeds.
  func settingQuantity(_ quantity: Int, for product: Product) -> Cart {
    var items = items
    if let index = items.firstIndex(where: { $0.product.id == product.id }) {
      if quantity <= 0 {
        items.remove(at: index)
      } else {
        items[index].quantity = quantity
      }
    } else if quantity > 0 {
      items.append(CartItem(product: product, quantity: quantity))
    }
    return Cart(items: items, currency: items.first?.product.currency ?? currency)
  }

  /// Builds a cart and its totals from lines.
  init(items: [CartItem], currency: String) {
    self.items = items
    self.currency = currency
    self.subtotalMinor = items.reduce(0) { $0 + $1.lineTotalMinor }
    self.itemCount = items.reduce(0) { $0 + $1.quantity }
  }

  init(items: [CartItem], subtotalMinor: Int, currency: String, itemCount: Int) {
    self.items = items
    self.subtotalMinor = subtotalMinor
    self.currency = currency
    self.itemCount = itemCount
  }
}

nonisolated struct CartItem: Identifiable, Hashable, Sendable {
  var product: Product
  var quantity: Int

  var id: String { product.id }
  var lineTotalMinor: Int { product.priceMinor * quantity }
  var lineTotal: Money { Money(minorUnits: lineTotalMinor, currency: product.currency) }
}

/// Cart lines from one seller.
nonisolated struct CartSellerGroup: Identifiable, Hashable, Sendable {
  let id: String
  let seller: SellerSummary?
  var items: [CartItem]
}
