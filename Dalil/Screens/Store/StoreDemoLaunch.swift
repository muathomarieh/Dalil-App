//
//  StoreDemoLaunch.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

#if DEBUG
import Foundation

/// DEBUG-only launch hooks for demos and screenshots of the in-memory Store, e.g.
/// `SIMCTL_CHILD_DALIL_DEMO_USER=seller SIMCTL_CHILD_DALIL_DEMO_ROUTE=product:exp-rum-sunset xcrun simctl launch …`.
/// - `DALIL_DEMO_CART`: `1` — prefills the cart.
/// - `DALIL_DEMO_USER`: `traveler` | `seller` — signs that sample user in.
/// - `DALIL_DEMO_ROUTE`: `store` | `product:<id>` | `seller:<id>` | `cart` | `checkout` | `orders` | `order:<id>` | `hub` | `editor` | `sellerOrders`.
enum StoreDemoLaunch {

  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  @MainActor
  static func signInIfRequested(store: InMemoryStore) {
    switch environment["DALIL_DEMO_USER"] {
    case "traveler": store.currentUserId = SampleData.traveler.id
    case "seller": store.currentUserId = CommerceSampleData.businessUser.id
    default: break
    }
  }

  /// `DALIL_DEMO_CART=1` fills the signed-in user's cart with a few sample lines.
  @MainActor
  static func seedCartIfRequested(_ store: InMemoryCommerceStore) {
    guard environment["DALIL_DEMO_CART"] == "1", let userId = store.currentUserId else { return }
    store.carts[userId] = [
      .init(productId: "phys-sun-pendant", quantity: 1),
      .init(productId: "phys-mud-mask", quantity: 2),
      .init(productId: "exp-rum-sunset", quantity: 2)
    ]
  }

  /// Demo routes are pushed only once per launch.
  @MainActor static var didOpenRoutes = false

  /// `true` when a demo route asks the app to open on the Store tab.
  static var opensStore: Bool { environment["DALIL_DEMO_ROUTE"] != nil }

  /// Routes to push on top of the Store tab.
  static var routes: [Route] {
    guard let raw = environment["DALIL_DEMO_ROUTE"] else { return [] }
    let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
    let argument = parts.count > 1 ? parts[1] : ""
    switch parts.first {
    case "product": return [.product(id: argument)]
    case "seller": return [.sellerStorefront(sellerId: argument)]
    case "cart": return [.cart]
    case "checkout": return [.cart, .checkout]
    case "orders": return [.orders]
    case "order": return [.orders, .orderDetail(orderId: argument)]
    case "hub": return [.sellerHub]
    case "editor": return [.sellerHub, .productEditor(productId: argument.isEmpty ? nil : argument)]
    case "sellerOrders": return [.sellerHub, .sellerOrders]
    default: return []
    }
  }
}
#endif
