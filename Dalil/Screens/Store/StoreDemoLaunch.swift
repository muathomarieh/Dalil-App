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
/// - `DALIL_DEMO_ROUTE`: `store` | `product:<id>` | `seller:<id>` | `cart` | `checkout` | `orders` | `order:<id>` | `hub` | `editor` | `sellerOrders`
///   | `detail:<placeId>` | `ar:<placeId>` | `settings` | `profile` | `addPost` | `chat` | `chat:<placeId>` | `emergency` (pushed from the Store tab).
/// - `DALIL_DEMO_TAB`: `home` | `community` | `store` | `profile`.
/// - `DALIL_DEMO_SCREEN`: `welcome` | `auth` | `ai`.
/// - `DALIL_DEMO_THEME`: `light` — sample users start with Dark Mode off.
/// - `DALIL_DEMO_DETAIL_TAB`: `about` | `reviews` | `arView` | `more` — the section a place opens on.
/// - `DALIL_DEMO_PHOTO`: an asset name (e.g. `petra-treasury-camels`) — the place opens the Photo Challenge and submits that image.
/// - `DALIL_DEMO_VOICE`: a question — the floating oryx is asked it as if spoken (the simulator's microphone is unreliable).
/// - `DALIL_DEMO_CHAT`: a question the AI chat sends when it opens (with `DALIL_DEMO_ROUTE=chat`).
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

  /// `DALIL_DEMO_THEME=light` turns every sample user's saved Dark Mode setting off.
  @MainActor
  static func applyThemeIfRequested(store: InMemoryStore) {
    guard environment["DALIL_DEMO_THEME"] == "light" else { return }
    for id in store.users.keys { store.users[id]?.settings.isDarkTheme = false }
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

  /// `DALIL_DEMO_TAB`: `home` | `community` | `store` | `profile` | `chat` — the tab to open on.
  static var tab: NavTabs? {
    switch environment["DALIL_DEMO_TAB"] {
    case "home": .home
    case "community": .community
    case "store": .store
    case "profile": .profile
    case "chat": .chat
    default: nil
    }
  }

  /// `DALIL_DEMO_SCREEN`: `welcome` | `auth` | `ai` — presented full screen over the app.
  static var screen: String? { environment["DALIL_DEMO_SCREEN"] }

  /// `DALIL_DEMO_DETAIL_TAB`: the place details section to open on.
  static var detailSection: DetailsScreen.Section? {
    environment["DALIL_DEMO_DETAIL_TAB"].flatMap { raw in DetailsScreen.Section.allCases.first { "\($0)" == raw } }
  }

  /// `DALIL_DEMO_VOICE`: a question the floating oryx hears on launch.
  static var voiceQuestion: String? { environment["DALIL_DEMO_VOICE"] }

  /// `DALIL_DEMO_CHAT`: a question the AI chat sends when it opens.
  static var chatQuestion: String? { environment["DALIL_DEMO_CHAT"] }

  /// `DALIL_DEMO_PHOTO`: bundled image the Photo Challenge submits on open (the simulator has no camera).
  static var photoChallengeAsset: String? { environment["DALIL_DEMO_PHOTO"] }

  /// `true` when a demo route asks the app to open on the Store tab.
  static var opensStore: Bool { environment["DALIL_DEMO_ROUTE"] != nil }

  /// Routes to push when the app opens (`MainScreen`).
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
    case "detail": return [.detail(placeId: argument)]
    case "ar": return [.detail(placeId: argument), .arExperience(placeId: argument)]
    case "settings": return [.settings]
    case "profile": return [.profile]
    case "user": return [.userProfile(userId: argument)]
    case "addPost": return [.addPost]
    case "chat":
      // A place's chat opens on top of its page, as in the app.
      let chat = Route.aiChat(placeId: argument, placeName: argument)
      return argument.isEmpty ? [chat] : [.detail(placeId: argument), chat]
    case "emergency": return [.emergency]
    default: return []
    }
  }
}
#endif
