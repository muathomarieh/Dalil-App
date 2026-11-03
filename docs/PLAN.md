# Dalil — Delivery Plan

Branch: `feature/backend-and-store` · one commit per phase · contract: [`docs/API.md`](API.md) · conventions: [`ARCHITECTURE.md`](../ARCHITECTURE.md)

## Decisions
| # | Decision | Why |
|---|---|---|
| D1 | Own backend: **Vapor 4 (Swift 6) + PostgreSQL + Fluent**, in `server/` of this repo | One language for the whole team; strong typing shared with the app; runs on any small Linux server. |
| D2 | Auth: email/password + **Sign in with Apple** + **Google**; server verifies identity tokens, issues its own JWT access (15 min) + rotating refresh tokens (30 d); app keeps tokens in **Keychain** | Standard mobile pattern; Apple sign-in is mandatory once Google is offered (guideline 4.8). |
| D3 | Images: pre-signed upload; `local` driver for dev, S3-compatible (Cloudflare R2) for prod | No image bytes through the API; cheap storage. |
| D4 | Store = **Dalil digital items via StoreKit 2 (IAP)** + **Business-seller marketplace for physical goods & experiences via an external payment provider** | App Store rules: digital goods must use IAP; physical goods/real-world services must not. |
| D5 | Payment provider pluggable; v1 ships `mock` | Stripe doesn't onboard Jordan-based businesses; Tap / HyperPay / PayTabs are the likely real choice — decide when the business entity is set up. |
| D6 | iOS talks to the API only through Repository protocols; in-memory repositories stay for previews/tests and as offline fallback when `API_BASE_URL` is unset | Screens never know which backend is live. |
| D7 | Hosting (later): one VPS + domain, Docker Compose, Caddy (auto-HTTPS), nightly off-server DB backups | Guide in `docs/DEPLOYMENT.md` (Phase 3). |

## Phase 1 — Structure (parallel)
| Agent | Owns | Delivers |
|---|---|---|
| **backend-core** | `server/` | Vapor project, migrations, seed, API §1–§6, tests against local Postgres, `server/README.md` |
| **ios-architecture** | `Dalil/App`, `Dalil/Data`, `Dalil/Services`, `Dalil/Config`, `Dalil/Preview`, `Dalil/Models`, `DalilTests`, `ARCHITECTURE.md` | `AppContainer` DI (no `DependencyContainer.shared`), `APIClient` + Keychain token store + auto refresh, DTOs/mappers, API repositories §1–§6, `AsyncStream` auth state, unit tests |

## Phase 2 — UI & Store (parallel)
| Agent | Owns | Delivers |
|---|---|---|
| **ui-audit** | all `Dalil/Screens/*` except `Store/`, `Seller/`; `Dalil/Views`, `Dalil/Utils`, `Resources` | Consistency, dark/light, Dynamic Type, accessibility, loading/empty/error states, ViewModels for screens without one |
| **store-ios** | `Dalil/Screens/Store/`, `Dalil/Screens/Seller/`, `Dalil/Models/Commerce/`, commerce protocols/repos/services (new files), `Dalil.storekit` | Store home, product detail, seller storefront, cart, checkout, orders, seller dashboard (Business users), StoreKit 2 digital purchases (local .storekit) |
| **backend-commerce** | `server/` (commerce modules) | API §7: sellers, products, cart, orders, mock payments, StoreKit JWS verification, tests |

## Phase 3 — Connect & ship-ready
| Agent | Delivers |
|---|---|
| **integration** | `AppContainer.live()` → API repositories; Apple + Google sign-in end-to-end; uploads; posts; store/cart/checkout/entitlements against the running local server; end-to-end smoke test |
| **lead review (me)** | Code review of the whole branch, fixes, `docs/DEPLOYMENT.md` (buy domain + VPS, DNS, deploy, backups), App Store checklist |

## Needs the owner (cannot be done by agents)
- Apple Developer Program account → Sign in with Apple capability, IAP products in App Store Connect.
- Google Cloud OAuth iOS client id (existing one in `Info.plist`) → paste into `Config`.
- Payment provider merchant account (Tap / HyperPay / PayTabs) when the business is registered.
- Buy domain + VPS when ready to go live (guide in Phase 3).
