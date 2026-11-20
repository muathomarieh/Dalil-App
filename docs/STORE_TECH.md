# Dalil Store — Technical Guide

> How the Store is built in the iOS app. Product overview: [`STORE.md`](STORE.md). Wire contract (binding): [`API.md` §7](API.md#7-store). App-wide rules: [`ARCHITECTURE.md`](../ARCHITECTURE.md).

## Layers

The Store follows the app's one-direction layering:

```
Screen (SwiftUI) → ViewModel (@Observable) → Commerce service → Repository → APIClient → Vapor server
                                                             ↘ InMemory repository (sample data, previews, tests)
```

All five commerce services are grouped in `CommerceServices` (`App/AppContainer+Commerce.swift`) and built once by `AppContainer`:

| Service (protocol in `Services/Commerce/CommerceServiceProtocols.swift`) | Responsibility |
|---|---|
| `StoreServiceProtocol` — `StoreService.swift` | Store home sections, product search/filter (paged), product and seller lookups, store config |
| `CartServiceProtocol` — `CartService.swift` | Cart state, add / change quantity / clear, cart badge count |
| `OrderServiceProtocol` — `OrderService.swift` | Checkout (with idempotency key), payment confirmation, order list / detail |
| `SellerServiceProtocol` — `SellerService.swift` | Seller profile, stats, own listings (create / edit / deactivate), incoming orders and status changes |
| `PurchaseServiceProtocol` — `PurchaseService.swift` | Digital purchases via StoreKit 2, entitlements ("owned"), restore, listening for transaction updates |

`AppStoreClientProtocol` (`Services/Commerce/AppStoreClient.swift`) wraps StoreKit:

- `StoreKitClient` — real StoreKit 2 (used when the app talks to the server).
- `PreviewAppStoreClient` — simulated App Store: every purchase succeeds with a fake signed transaction. Used in sample-data mode, previews and tests, so no Apple Account prompt appears.

## Models (`Models/Commerce/`)

`Product`, `SellerProfile`, `Cart`, `Order`, `SellerOrder`, `Entitlement`, `StoreHome`, `Money`. Pure Foundation types — no DTOs or StoreKit types leak into them. Money is stored in **minor units** (`priceMinor`, e.g. 55.000 JOD = 55000) with a currency code; `Money` formats it for display.

## Screens

| Folder | Screen | Notes |
|---|---|---|
| `Screens/Store/` | `StoreScreen` | Tab root. `LazyVStack` with a pinned `StoreFilterBar` section header; home sections or search results (`isBrowsing`). |
| `Screens/Store/ProductDetail/` | `ProductDetailScreen` | Gallery, seller row, purchase bar — "Add to cart" for physical/experience, Apple purchase for digital. |
| `Screens/Store/SellerStorefront/` | `SellerStorefrontScreen` | One seller's profile and listings. |
| `Screens/Store/Cart/` | `CartScreen` | Lines with `QuantityStepper`, subtotal, checkout CTA. |
| `Screens/Store/Checkout/` | `CheckoutScreen` | `AddressForm` (only if the cart has physical goods), totals, `OrderConfirmationView`. |
| `Screens/Store/Orders/`, `OrderDetail/` | `OrdersScreen`, `OrderDetailScreen` | History and status timeline, refund labels. |
| `Screens/Seller/SellerHub/` | `SellerHubScreen` | Business users: profile, stats, listings. |
| `Screens/Seller/ProductEditor/` | `AddEditProductScreen` | Create / edit a physical or experience listing with photo upload. |
| `Screens/Seller/SellerOrders/` | `SellerOrdersScreen` | Ship / deliver / cancel the seller's slice of each order. |

Navigation uses the app `Router` (`App/Router.swift`): `.product(id:)`, `.sellerStorefront(sellerId:)`, `.cart`, `.checkout`, `.orders`, `.orderDetail(orderId:)`, `.sellerHub`, `.productEditor(productId:)`, `.sellerOrders`. Account-only actions go through `requireSignIn` (the `requestSignIn` environment action).

### Store home cards

| View | Used for |
|---|---|
| `Screens/Store/Views/FeaturedCarousel` | Featured carousel |
| `Screens/Store/Views/DigitalTicketCard` | "Dalil Exclusives" — ticket shape (`TicketShape`) with coral border |
| `Screens/Store/Views/ExperienceCard` | "Experiences near you" |
| `Views/Store/ProductCard` | Grids (home, search results, storefront) |
| `Screens/Store/Views/TopSellerBubble` | Top sellers |

`ExperienceCard` and `ProductCard` share `.storeCardSurface(cornerRadius:)` (`Views/Store/StoreCardSurface.swift`): inset content, slate background and a visible border. Keep inner artwork radius = card radius − padding (8) so corners stay concentric.

## Data sources

`AppContainer.live(config:)` picks the backend from `API_BASE_URL` (xcconfig → Info.plist → `AppConfig`):

| `API_BASE_URL` | Store data | App Store client |
|---|---|---|
| empty (current local setup via `Config/Secrets.xcconfig`) | `InMemory*` commerce repositories over `CommerceSampleData` | `PreviewAppStoreClient` |
| set (e.g. `http://localhost:8080` or production) | `API*` repositories → Vapor server | `StoreKitClient` |

### Sample-data mode (now)

- Starts signed in as the sample traveler (`traveler@dalil.dev` / `DalilDemo123!`). A Business account for the Seller Hub: `business@dalil.dev`, same password.
- Sample content: 7 sellers, 9 physical products, 9 experiences, 6 digital items (`Data/Repositories/InMemory/CommerceSampleData.swift`).
- Checkout behaves like the server's `mock` payment provider: orders are paid immediately; cancelled paid orders are refunded immediately.
- The sign-in full-screen cover in `Screens/Root/RootScreen.swift` is temporarily commented out — restore it once the server is live (sign-in will be required).

### Debug launch shortcuts (`Screens/Store/StoreDemoLaunch.swift`, DEBUG only)

Set as scheme environment variables (or `SIMCTL_CHILD_*` with `simctl launch`):

| Variable | Values | Effect |
|---|---|---|
| `DALIL_DEMO_USER` | `traveler` \| `seller` | Sign in as that sample user |
| `DALIL_DEMO_CART` | `1` | Pre-fill the cart |
| `DALIL_DEMO_ROUTE` | `store`, `product:<id>`, `seller:<id>`, `cart`, `checkout`, `orders`, `order:<id>`, `hub`, `editor`, `sellerOrders` | Open the Store tab and push that screen |

## Rules to keep (see `API.md` §7.1)

1. Digital items: Dalil only, StoreKit 2 only, never in the cart.
2. Sellers list only `physical` or `experience`, never the Dalil-only categories `arTours`, `guides`, `subscription` (server answers 422).
3. The server is the source of truth for prices, stock, order status and entitlements; the app never does read-modify-write on them.
4. The App Store catalog (6 products) is mirrored in the server seed, `Resources/Dalil.storekit`, `CommerceSampleData` and `PreviewAppStoreClient` — `DalilTests/ContractTests` keeps them in sync.

## Before going live

- Deploy the server (`docs/DEPLOYMENT.md`) and set `API_BASE_URL` for Release.
- Create the 6 in-app products in App Store Connect.
- Pick and integrate a payment provider (Tap / HyperPay / PayTabs) — one new server file; until then production runs with `PAYMENT_PROVIDER=disabled` ("Checkout coming soon").
- Restore the sign-in cover in `RootScreen`.
