# Dalil Server

Vapor 4 (Swift 6) + PostgreSQL + Fluent backend for the Dalil iOS app.
The API contract is [`../docs/API.md`](../docs/API.md); this server implements all of it (§0–§7).

## Requirements

- Swift **6.2+** toolchain (Xcode 26+). A transitive dependency (`swift-configuration`) needs tools 6.2.
  On a Mac with several Xcodes, prefix commands with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- PostgreSQL 14+ (developed against Homebrew `postgresql@18`).

## Run locally

```bash
# 1. Postgres
brew services start postgresql@18          # or: pg_ctl -D .pgdata -l .pgdata/log start
createdb dalil_dev
createdb dalil_test

# 2. Environment (optional in development — sensible defaults are built in)
cp .env.example .env                        # then edit; `.env` is gitignored
# Without .env, DATABASE_URL defaults to postgres://$USER@localhost:5432/dalil_dev

# 3. Migrate, seed, serve
swift run App migrate --yes
swift run App seed                          # idempotent; add --skip-demo-users for reference data only
swift run App serve --port 8080             # http://localhost:8080/v1, health at /health
```

To reset the database: `swift run App migrate --revert --yes && swift run App migrate --yes`.

### Dev-only seed accounts

| Email | Password | Type |
|---|---|---|
| `traveler@dalil.dev` | `DalilDemo123!` | Traveler (has 2 achievements and 1 post) |
| `business@dalil.dev` | `DalilDemo123!` | Business — seller "Wadi Musa Silver Workshop" |
| `madaba@dalil.dev` | `DalilDemo123!` | Business — seller "Madaba Mosaic Studio" |
| `deadsea@dalil.dev` | `DalilDemo123!` | Business — seller "Dead Sea Cosmetics Co-op" |
| `wadirum@dalil.dev` | `DalilDemo123!` | Business — seller "Wadi Rum Camp & Tours" |

These exist only for local development. Never seed them into production (`seed --skip-demo-users`).

Seeded content mirrors the iOS `SampleData`: Petra, The Siq and Dead Sea (stable ids
`7782cc42-…`, `76211455-…`, `0e721471-…`), the Al-Khazneh AR experience, and 12 attraction achievements.

Store seed (`Features/Store/StoreSeed.swift`, stable ids, prices in JOD minor units):
- **Dalil digital items** (always seeded, also with `--skip-demo-users`) — the canonical App Store
  catalog (docs/API.md §7.6, mirrored by the app's `Dalil.storekit`): `com.dalil.ar.petra.premium`
  (2.990), `com.dalil.ar.jerash.premium` (2.490), `com.dalil.guide.amman.food` (1.990),
  `com.dalil.guide.wadirum.nightsky` (1.490), `com.dalil.cosmetic.frame.golden` (0.990),
  `com.dalil.pro.monthly` (3.990, auto-renewable). The server price is display-only — the charged
  price is whatever App Store Connect / the `.storekit` file says.
- **Demo marketplace** (dev only): the four sellers above with 16 physical goods / experiences.
- **Images** are iOS asset-catalog names (`petra5`, `petra6`, `gate_for_petra`, `DeadSea`, `Siq`,
  `augmented-reality`), exactly like seeded places: the app should treat an image string that is not
  an absolute URL as a bundled asset. Seller-created products must use upload URLs (`MEDIA_BASE_URL`).
  Re-seeding updates content but never resets stock, so demo orders survive.

## Test

```bash
swift test
```

Tests run against the `dalil_test` database (override with `DATABASE_URL_TEST`). The schema is
reverted and re-migrated once per run and all tables are truncated before each test, so the database
can contain anything. Uploaded test files go to `Storage/test/`.

## Layout

```
Sources/App
├── entrypoint.swift, configure.swift, routes.swift
├── Core
│   ├── Config        AppConfig — every env var, validated at boot
│   ├── Errors        APIError / {error, code, reason}
│   ├── Middleware    APIErrorMiddleware, RateLimitMiddleware (no-op limiter hook)
│   ├── Pagination    Page<T>, opaque keyset cursor over (created_at desc, id desc)
│   ├── Database      FeatureModule registry, SQL helpers
│   └── Commands      `seed`
└── Features/<Feature>/{Models,Migrations,DTOs,Controllers,Services}
    Auth · Users · Places (incl. AR) · Posts · Achievements · Uploads · Store
```

Each feature is a `FeatureModule` exposing its migrations and routes; `Features.all` lists them in
dependency order. The Store lives in `Features/Store/{Models,Migrations,DTOs,Controllers,Services,Payments,AppStore}`
with migrations `2026_11_03_09x0_*` and `2026_11_05_09x0_*` (orders survive account deletion, refunds).

## Implementation notes

- **Auth** — bcrypt passwords; HS256 access JWT (15 min; `sub`, `exp`, `iat`, `typ`, `role`);
  opaque 256-bit refresh tokens stored as SHA-256 hashes, rotated atomically
  (`UPDATE … WHERE revoked_at IS NULL RETURNING`), reuse of a revoked token revokes the whole family.
  Apple / Google identity tokens are verified against their JWKS by vapor/jwt with `aud` =
  `APPLE_BUNDLE_ID` / `GOOGLE_CLIENT_ID`; accounts link by **verified** email only.
  `users.email_verified_at` is set whenever Apple / Google vouch for the email. A verified social
  email that matches an *unverified* (email/password) account claims it in one transaction: identity
  linked, email verified, `password_hash` cleared and all of the user's refresh-token families revoked
  (pre-account-hijacking defence). **TODO:** email verification by link and password reset.
- **Likes** — `post_likes (user_id, post_id)` composite PK; `posts.likes_count` maintained by an
  `AFTER INSERT OR DELETE` trigger, so like/unlike are single idempotent statements.
- **Search** — generated, GIN-indexed `places.search_vector` (`simple` config, weighted
  name > subtitle > description); queries are prefix matches (`pet` → Petra). Posts have the same
  over title + hashtags > text (`posts.search_vector`, via the IMMUTABLE `dalil_hashtags_text`).
- **Trending posts** — `GET /posts?sort=trending`: likes in the last 7 days (correlated count on
  `post_likes (post_id, created_at)`), then newest; the window is frozen in the cursor for stable paging.
- **Levels** — `UserStats.nextLevelXP` comes from `UserLevels.xpRequired(after:)`; the app never derives it.
- **Uploads** — `POST /v1/uploads` returns a presigned ticket. `local` driver: HMAC-signed
  `PUT /v1/uploads/local/:key` (10 MB max, content sniffed against the declared type, single use),
  files served from `Storage/media` at `/media/<key>`. `s3` driver: SigV4 query-presigned PUT
  (path-style; works with R2/MinIO/AWS). Only URLs under `MEDIA_BASE_URL` are accepted for
  `avatarURL` / `imageURLs`.
- **Account deletion** — `DELETE /v1/me` (`AccountDeletion`) in one transaction: cancels the user's
  `pendingPayment` orders (stock restored), cancels their `paid` seller slices with a refund (stock
  restored), redacts the address of their orders to city + country, then deletes the user row. Owned
  tables cascade; `orders.buyer_id` and `order_fulfillments.seller_id` are `ON DELETE SET NULL`
  (migration `2026_11_05_0900`), so the other side keeps its order history. Refunds are settled with
  the provider after commit.

## Store (API.md §7)

**Schema.** `seller_profiles` (one per Business user) · `products` (generated GIN `search_vector`;
CHECKs enforce §7.1: `digital ⇔ seller_id IS NULL AND app_store_product_id IS NOT NULL`, non-digital ⇒
seller and no IAP id, `stock` only on physical, `price_minor > 0`) · `cart_items` (PK `user_id, product_id`) ·
`orders` (unique `(buyer_id, idempotency_key)` and `(payment_provider, payment_reference)`, `total = subtotal + shipping`) ·
`order_items` (snapshot of title / image / unit price / kind; `product_id`, `seller_id` `ON DELETE SET NULL`) ·
`order_fulfillments` — **the `SellerOrder`**: one row per `(order, seller)` with that seller's subtotal,
status, tracking number and refund (`refund_status` none | required | refunded, `refund_minor`);
`orders.status` is the buyer-facing aggregate · `payment_events`
(unique `(provider, event_id)`) · `entitlements` (unique `original_transaction_id`).

**Browse.** Listings only show active products; `GET /products/:id` also returns inactive ones
(`isActive: false`) so carts and order history can render them. Every `sort` has a stable keyset
`(key, id)`; the cursor encodes the sort and the last row's key **values** and the next page filters on
those values (never re-reading the row, so a price / rating edit between pages can't skip or repeat
rows; timestamps are bound exactly via `Keyset.timestamp`). Reusing a cursor with another sort → 400.
`/store/home`: `featured` = non-digital by `rating × reviewCount`, `digital` by price, `experiences`
newest, `souvenirs` = physical `souvenirs`+`crafts` newest, `topSellers` by `rating × reviewCount` (10 each).

**Sellers.** `/me/seller/**` checks `users.user_type = Business` in the database (403 otherwise) and
ownership on every product (403). `DELETE` is a soft delete. Sellers cannot list `digital` items or the
Dalil-only categories `arTours`, `guides`, `subscription` (422). Currencies: `JOD`, `USD`, `EUR`.

**Checkout** (`POST /me/orders`) — one transaction: lock the buyer's cart rows, re-check the
idempotency key, lock the products `FOR UPDATE` in id order, validate (active, not digital, stock,
single currency, address when anything physical), snapshot prices, decrement stock, insert order +
items + one fulfillment per seller, clear the cart. Concurrent buyers of the last unit serialize on the
product row (the loser gets 422); concurrent requests with the same key return the same order.
Shipping is a flat fee per seller with physical goods (2.500 JOD / 3.50 USD / 3.50 EUR; experiences
never ship). The provider payment is created **after** commit (no network I/O while rows are locked);
if it fails the order stays `pendingPayment` and retrying with the same key creates it.

**Order states.** `pendingPayment → paid` (payment), `pendingPayment → cancelled` (payment failed;
stock restored). Seller, on their own slice: `paid → shipped | delivered | cancelled`,
`shipped → delivered`; cancelling restores that slice's stock and records a refund (`required`, slice
subtotal + its shipping share), settled after commit via `PaymentProvider.refund` (`OrderRefunds`;
`mock` refunds at once, `disabled` leaves it `required`). The order becomes `refunded` when all slices
are cancelled and refunded, `cancelled` when all are cancelled, `delivered` / `shipped` when all live
slices are, else `paid`. Every transition locks the
order row first (order → fulfillment → products), so concurrent updates are serialized.

**Seller stats.** `GET /me/seller/stats`: active / hidden listings, open slices (`paid`, `shipped`),
revenue of `paid`/`shipped`/`delivered` slices created this calendar month (UTC) in the seller's top currency.

**Unpaid-order expiry.** `PendingOrderExpiry` (a `LifecycleHandler`, `serve` only) sweeps every
`ORDER_EXPIRY_INTERVAL_SECONDS` (60) and cancels `pendingPayment` orders older than
`ORDER_PAYMENT_TIMEOUT_MINUTES` (30), restoring stock. Each order is claimed in its own transaction with
`FOR UPDATE SKIP LOCKED`, so several instances never block each other or double-cancel, and an order
being paid right now is skipped. Paying an expired order → 409.

**Payments.** `PaymentProvider` protocol (`createPayment`, `payment`, `confirm`, `parseWebhook`, `refund`);
a new provider is one file plus one line in `PaymentProviders.make`. `disabled` (the production
default until a real gateway is integrated): checkout and `confirm-payment` → 503 `unavailable`, webhooks
→ 404, `GET /store/config` → `checkoutEnabled: false`; everything else in the Store works. Only `serve`
needs a constructible provider: `migrate` / `seed` fall back to `disabled` with a warning, so they never
depend on payment config. `mock` (dev/test):
`confirm-payment` marks the order paid (`providerReference: "fail"` simulates a decline → 402).
Webhook `POST /v1/webhooks/payments/:provider`: the provider verifies the signature on the raw body
(mock: header `X-Mock-Signature` = hex HMAC-SHA256 of the body with `PAYMENT_WEBHOOK_SECRET`; body
`{"id","type":"payment.succeeded"|"payment.failed","reference"?,"orderId"?}` — `orderId` stands in for
a real provider's metadata); the event row and its effect commit in one transaction, so redeliveries are
no-ops (`{"received":true,"duplicate":true}`). The order is resolved by the event's order id first, then
by payment reference; if neither matches yet (webhook raced the checkout's reference write), nothing is
recorded and the answer is 409 so the provider retries.

**StoreKit 2** (`POST /me/entitlements/apple`). Verified with Apple's
[`app-store-server-library-swift`](https://github.com/apple/app-store-server-library-swift)
`SignedDataVerifier`: x5c chain validated (RFC 5280) up to **Apple Root CA - G3**
(`Sources/App/Resources/AppleRootCA-G3.pem`, SHA-256-pinned at boot), Apple intermediate / receipt
OIDs, ES256 signature, `bundleId == APPLE_BUNDLE_ID`, environment; OCSP revocation checks in
production. Sandbox is always accepted (TestFlight / App Review), Production only when
`APPLE_APP_APPLE_ID` is set, unsigned Xcode `.storekit` transactions only in development
(`APPLE_ALLOW_XCODE_TRANSACTIONS`). The product id must map to an active digital product (422).
Idempotent per `originalTransactionId`; newer renewals update `expires_at`, older replays never roll
it back, revocations hide the entitlement; a purchase linked to another account → 409, and an
`appAccountToken` (set it to the Dalil user id when purchasing) that is not the caller → 403.
`GET /me/entitlements` and `isOwned` only count non-revoked, non-expired entitlements.

## Environment variables

| Variable | Required in prod | Default (dev) | Purpose |
|---|---|---|---|
| `DATABASE_URL` | yes | `postgres://$USER@localhost:5432/dalil_dev` | Postgres URL; `?tlsmode=require` etc. |
| `DATABASE_URL_TEST` | — | `postgres://$USER@localhost:5432/dalil_test` | Used by `swift test` |
| `JWT_SECRET` | yes (≥ 32 bytes) | insecure dev value | HS256 key; also derives the local-upload HMAC key |
| `APPLE_BUNDLE_ID` | yes | `com.eightbitbiss.Dalil` | Expected `aud` of Apple identity tokens and `bundleId` of StoreKit transactions (the app's `PRODUCT_BUNDLE_IDENTIFIER`) |
| `GOOGLE_CLIENT_ID` | yes | the app's iOS client id | Expected `aud` of Google ID tokens; must equal `GOOGLE_CLIENT_ID` in `Dalil/Config/*.xcconfig` |
| `PUBLIC_BASE_URL` | yes | `http://localhost:8080` | Origin used to build local upload URLs |
| `STORAGE_DRIVER` | — | `local` | `local` or `s3` |
| `MEDIA_BASE_URL` | if `s3` | `$PUBLIC_BASE_URL/media` | Prefix of public image URLs |
| `LOCAL_STORAGE_PATH` | — | `./Storage` (`./Storage/test` in tests) | Root for the local driver |
| `S3_ENDPOINT`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | if `s3` | — | Bucket credentials |
| `S3_REGION` | — | `auto` | SigV4 region (`auto` for R2) |
| `BCRYPT_COST` | — | `12` (`4` in tests) | Password hashing cost |
| `PAYMENT_PROVIDER` | — | `mock` (`disabled` in production) | `disabled` \| `mock` \| `tap` \| `hyperpay` \| `stripe` (`mock` refused in production; `tap`/`hyperpay`/`stripe` make `serve` fail until implemented) |
| `PAYMENT_WEBHOOK_SECRET` | unless `disabled` (≥ 32 bytes) | insecure dev value | Verifies payment webhooks |
| `ORDER_PAYMENT_TIMEOUT_MINUTES` | — | `30` | Unpaid orders older than this are cancelled, stock restored |
| `ORDER_EXPIRY_INTERVAL_SECONDS` | — | `60` (`0` under `swift test`) | Expiry sweep interval; `0` disables it |
| `APPLE_APP_APPLE_ID` | yes | — | Numeric App Store app id; needed to accept Production StoreKit transactions |
| `APPLE_ALLOW_XCODE_TRANSACTIONS` | must be off | `true` in development, else `false` | Accept unsigned Xcode `.storekit` transactions |
| `LOG_LEVEL` | — | `info` | Vapor log level |

In `production` the server refuses to boot and lists every missing required variable.

## Docker (deployment, later)

```bash
cp .env.example .env   # fill in production values + POSTGRES_PASSWORD
docker compose up -d db
docker compose run --rm migrate
docker compose run --rm app seed --skip-demo-users --env production
docker compose up -d app
```

The app listens on `127.0.0.1:8080`; put Caddy (auto-HTTPS) in front, per `docs/PLAN.md` D7.
