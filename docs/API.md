# Dalil API — v1 Contract

> **Domain contract** for the Supabase backend (`supabase/`) and the iOS app (`Dalil/Data/`): shapes, rules
> and error codes. Change this file first, then both sides. The REST paths below describe the original
> API; [`supabase/NOTES_CORE.md`](../supabase/NOTES_CORE.md) and [`NOTES_STORE.md`](../supabase/NOTES_STORE.md)
> map each one to its table, RPC or Edge Function, and [`database/QUERIES.md`](database/QUERIES.md) shows the SQL.

## 0. Conventions

| Topic | Rule |
|---|---|
| Base URL | Supabase project URL (`SUPABASE_URL`): `/rest/v1` (tables, RPCs), `/functions/v1` (Edge Functions) |
| Format | JSON, UTF-8. Keys are **camelCase**. |
| IDs | UUID strings (lowercase). |
| Dates | ISO-8601 with timezone, e.g. `2026-11-03T10:15:00Z`. |
| Money | `priceMinor: Int` in the currency's minor unit + `currency: String` (ISO-4217). Default currency `JOD` (1 JOD = 1000 minor units). Never use floating point for money. |
| Auth | `Authorization: Bearer <accessToken>` on every endpoint marked 🔒. |
| Pagination | Request `?limit=20&cursor=<opaque>` (limit max 50). Response `Page<T>` = `{ "items": [T], "nextCursor": String? }`. `nextCursor == null` → last page. Keyset on `(createdAt desc, id desc)`. The cursor carries the last row's sort-key **values** (not a pointer to the row), so edits to that row between pages never skip or repeat other rows. |
| Optional fields | A `nil` value is **omitted** from responses (never sent as `null`), e.g. `UserSummary` without an avatar has no `avatarURL` key. Clients decode a missing key as `nil`. In PATCH bodies an absent key means "unchanged"; where clearing is allowed it is documented (`stock`/`placeId`/`city: null`). |
| Errors | Non-2xx body: `{ "error": true, "code": String, "reason": String }`. `code` ∈ `bad_request`, `unauthorized`, `forbidden`, `not_found`, `conflict`, `validation_failed`, `payment_failed`, `unavailable`, `internal`. `reason` is human-readable and safe to show. |
| Status codes | 200 OK · 201 Created · 204 No Content · 400 · 401 (missing/expired token → client refreshes once) · 402 (`payment_failed`) · 403 · 404 · 409 · 422 · 500 · 503 (`unavailable`, retry later) |
| 400 vs 422 | **400 `bad_request`**: the request itself is malformed — unparsable JSON, wrong JSON types, bad query parameters (unknown `category`/`kind`/`sort`/`status` filter, non-UUID id filter, invalid or mismatched `cursor`). **422 `validation_failed`**: well-formed but breaks a rule — field lengths/ranges, unknown enum value *in a body*, business rules (digital item in cart, over stock, mixed currencies, missing address, unknown `placeId`). |

---

## 1. Auth

Access token: JWT (HS256), 15 min, claims `sub` (user id), `exp`, `iat`, `typ: "access"`, `role` (`traveler` | `business` | `admin`).
Refresh token: opaque random 256-bit string, 30 days, stored **hashed** server-side, **rotated** on every refresh (old one revoked; reuse of a revoked token revokes the whole family).

```
AuthResponse = { accessToken: String, refreshToken: String, expiresIn: Int /*seconds*/, user: User }
```

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/auth/register` | `{ email, password, displayName, userType }` | 201 `AuthResponse` — 409 `conflict` if email taken; 422 if `password` is not 8–72 characters (bcrypt uses 72 bytes; longer is rejected, never truncated), `displayName` not 1–50, or the email is invalid. Emails are trimmed + lowercased. |
| POST | `/auth/login` | `{ email, password }` | 200 `AuthResponse` — 401 on bad credentials |
| POST | `/auth/apple` | `{ identityToken, displayName?, userType? }` | 200 `AuthResponse` — server verifies token with Apple JWKS, `aud` = iOS bundle id |
| POST | `/auth/google` | `{ idToken, userType? }` | 200 `AuthResponse` — server verifies token with Google JWKS, `aud` = iOS client id |
| POST | `/auth/refresh` | `{ refreshToken }` | 200 `AuthResponse` |
| POST | `/auth/logout` | `{ refreshToken }` | 204 |

Apple/Google: first sign-in creates the user (linking by **verified** email if a user already exists); `userType` defaults to `Traveler` and is ignored for existing users.
- **Email verification.** An account's email counts as verified once Apple or Google vouched for it (`users.email_verified_at`). Email/password registrations are unverified — verification by emailed link is a **TODO** (not in v1).
- **Claiming an unverified account.** When a verified Apple/Google email matches an account whose email is *not* verified, the provider has proven who owns the address (protection against pre-account hijacking). In one transaction the identity is linked, the email marked verified, the account's **password removed** and **every refresh token revoked**: whoever registered the address can no longer sign in with that password, and their refresh tokens get 401. The owner can set a password again once password reset exists (TODO). Linking to an already verified account behaves as before (sessions kept). Apple sends the name only on the first authorization, so the app passes `displayName` from `ASAuthorizationAppleIDCredential.fullName` (scopes `.fullName, .email`). Server config: `APPLE_BUNDLE_ID` = iOS bundle id (`com.eightbitbiss.Dalil`), `GOOGLE_CLIENT_ID` = iOS OAuth client id (same value as the app's `GOOGLE_CLIENT_ID` xcconfig). Invalid tokens → 401.

---

## 2. Users 🔒

```
UserType   = "Traveler" | "Business"
UserStats  = { level: Int, currentXP: Int, nextLevelXP: Int, currentTitle: String, stampsCollected: Int, placesVisited: Int }
             // nextLevelXP: XP needed to reach level + 1 — the server owns the levelling rule (today (level + 1) × 100);
             // the app shows currentXP / nextLevelXP and never computes it
UserSettings = { notificationsEnabled, emailNotifications, pushNotifications, locationSharing: Bool, language: String, isDarkTheme: Bool }
User       = { id, email, userType, displayName, bio, avatarURL: String?, stats: UserStats, settings: UserSettings, createdAt, updatedAt }
UserSummary = { id, displayName, avatarURL: String?, level: Int }
```

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/me` | — | `User` |
| PATCH | `/me` | `{ displayName?, bio?, avatarURL?, settings? }` | `User` |
| DELETE | `/me` | — | 204 — deletes account and all owned data (App Store guideline 5.1.1(v)); see below |
| GET | `/users/:id` | — | `UserSummary` |
| GET | `/users/:id/profile` | — | `PublicProfile` = `{ id, displayName, bio, avatarURL?, stats, createdAt }` (no email, settings or role) |
| GET | `/me/achievements` | — | `[Achievement]` |
| GET | `/users/:id/achievements` | — | `[Achievement]`, newest first (any signed-in user; migration `20261221000200`) |

A user's posts come from `GET /posts?authorId=:id`. Tapping an author anywhere (post, comment, review) opens that public profile; your own opens `/me`.

`DELETE /me` runs in one transaction before the user row is removed: the user's own unpaid (`pendingPayment`) orders are cancelled and their stock restored; as a seller, every `paid` slice is cancelled with a refund (§7.3) and its stock restored (`shipped` / `delivered` slices are kept); the shipping address of the user's orders is redacted to `city` + `country`. Orders and slices are **kept** for the other party: a deleted buyer is omitted from `SellerOrder.buyer` (the app shows "Deleted user"), a deleted seller's lines keep their snapshot with `sellerId` omitted.

---

## 3. Places & AR (public, no auth)

```
PlaceCategory = "historical" | "cultural" | "natural" | "religious" | "entertainment" | "food" | "shopping"
GeoLocation  = { latitude: Double, longitude: Double, address: String, city: String }
DaySchedule  = { isOpen: Bool, openTime: String?, closeTime: String? }       // "09:00"
OpeningHours = { monday…sunday: DaySchedule }
Place = { id, name, subtitle, description, location: GeoLocation, category: PlaceCategory,
          images: [String], rating: Double, reviewCount: Int, keyFacts: [String],
          openingHours: OpeningHours, pricing: Int, accessibility: Bool,
          narrationURL: String?, createdAt, updatedAt }
```

**Content language.** Place and AR texts exist in English and, optionally, Arabic. The client asks for
both and shows the Arabic value when the app's language is Arabic, falling back to English when the
Arabic value is missing or blank: `name`, `subtitle`, `description`, `location.address`,
`location.city`, `keyFacts` (the list as a whole) and `ARExperience.title` / `subtitle`. On Supabase
these are the `*_ar` columns. `narrationURL` is the absolute URL of a spoken MP3 of the place
(`place-audio/<slug>/narration.<en|ar>.mp3`), picked the same way (Arabic, else English); null means no
narration and the details screen hides **Listen**.

| Method | Path | Query | Response |
|---|---|---|---|
| GET | `/places` | `category?`, `q?` (full-text), `limit`, `cursor` | `Page<Place>` |
| GET | `/places/trending` | `limit?` (default 10) | `[Place]` — ordered by `rating * reviewCount` desc |
| GET | `/places/:id` | — | `Place` |
| GET | `/places/:id/ar-experience` | — | `ARExperience` — 404 if the place has none |

```
ARExperience  = { id, placeId, title, subtitle, modelSource: ARModelSource, initialSize: Double /*metres, longest side*/ }
ARModelSource = { type: "bundled", fileName: String } | { type: "remote", url: String } | { type: "placeholder" }   // flat; unused keys omitted
```

Places are admin-managed (seed / migrations) in v1. `q` is a prefix full-text match (`pet` → Petra) over name > subtitle > description in both languages, plus a whole-phrase infix match (needed for Arabic, e.g. `بتراء`); Arabic diacritics are ignored, as are non-alphanumerics.
**Images** (`Place.images`, seeded `Product.imageURLs`, seller `logoURL`/`coverURL`) are either absolute URLs or **iOS asset-catalog names** (`petra-monastery-above`, `petra-monastery-cave-frame`, …): a value that is not an absolute URL is a bundled asset. User-provided images are always upload URLs (§6).

---

## 4. Posts

```
PostCategory = "trending" | "historical" | "food" | "culture" | "adventure" | "personal"
Post = { id, author: UserSummary, title: String?, text: String, hashtags: [String], category: PostCategory,
         placeId: String?, placeName: String?, location: String?, imageURLs: [String],
         likesCount: Int, likedByMe: Bool, commentsCount: Int, createdAt, updatedAt }
PostComment = { id, postId, author: UserSummary, text: String, createdAt }
```

| Method | Path | Body / Query | Response |
|---|---|---|---|
| GET | `/posts` | `category?`, `placeId?`, `authorId?`, `q?`, `sort?` (`newest` default \| `trending`), `limit`, `cursor` | `Page<Post>` — auth optional (`likedByMe` false when anonymous) |
| GET | `/posts/:id` | — | `Post` |
| POST 🔒 | `/posts` | `{ title?, text, hashtags, category, placeId?, location?, imageURLs }` | 201 `Post` — `text` ≤ 500 chars, ≤ 4 images, text or image required |
| PATCH 🔒 | `/posts/:id` | `{ title?, text?, hashtags?, category?, location? }` | `Post` — author only (403) |
| DELETE 🔒 | `/posts/:id` | — | 204 — author only |
| PUT 🔒 | `/posts/:id/like` | — | `{ likesCount: Int, likedByMe: true }` — idempotent |
| DELETE 🔒 | `/posts/:id/like` | — | `{ likesCount: Int, likedByMe: false }` — idempotent |
| GET | `/posts/:id/comments` | `limit`, `cursor` | `Page<PostComment>` — oldest first, `(createdAt asc, id asc)` |
| POST 🔒 | `/posts/:id/comments` | `{ text }` | 201 `PostComment` — trimmed, 1–500 chars (422); missing post → 404 |
| DELETE 🔒 | `/comments/:id` | — | 204 — the comment's author, the post's author or an admin; anyone else 404. Comments are never edited |

`likesCount` and `commentsCount` are maintained by the database (triggers), never read-modify-write.
Supabase: `post_comments_feed` (reads), `post_comments` (insert `post_id, text`; delete), migration
`20261221000100_post_comments.sql`.

- **Hashtags** are normalised on create/update: trimmed, leading `#` removed, empties dropped, case-insensitive duplicates removed (first spelling kept); ≤ 10 tags, each ≤ 50 chars (422). Clients may send `#petra` or `petra`; responses never contain `#`.
- **`q`**: prefix full-text match over title, hashtags (weight A) and text (B), every term must match, `#` and punctuation ignored (`#petr` finds `Petra`); combines with all filters and both sorts. A query with no letters/digits is ignored.
- **`sort=newest`** (default): `(createdAt desc, id desc)`.
- **`sort=trending`**: likes received in the last 7 days desc, then `createdAt desc, id desc`. The 7-day window is fixed when the first page is served and carried in the cursor, so likes arriving mid-scroll never skip or repeat rows. Cursors are sort-specific; using one with the other sort → 400. The app's "Trending" chip uses this; the other chips filter by `category` (newest).

---

## 5. Achievements (public)

```
AchievementRarity = "common" | "rare" | "epic" | "legendary"
Achievement = { id, title, description, imageURL, rarity, xpReward: Int }
```

| GET | `/achievements` | → `[Achievement]` |
|---|---|---|

---

## 6. Uploads 🔒

Two-step upload so image bytes never pass through JSON.

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/uploads` | `{ kind: "avatar" \| "post" \| "product", contentType: "image/jpeg" \| "image/png" \| "image/heic" }` | `{ uploadURL: String, method: "PUT", headers: {String:String}, publicURL: String }` |

Client then `PUT`s raw bytes to `uploadURL` with `headers`, and uses `publicURL` in later requests. Max 10 MB.
Drivers (server env `STORAGE_DRIVER`): `local` (dev — server accepts the PUT at `/v1/uploads/local/:key` 🔒 and serves files from `/media/...`) and `s3` (prod — presigned URL to any S3-compatible bucket, e.g. Cloudflare R2).

---

## 7. Store

### 7.1 Rules (App Store compliance — do not break)
- **Digital items** (premium AR tours, city guides, profile frames, Dalil Pro) are sold **only by Dalil** and **only via Apple In-App Purchase** (StoreKit 2). `sellerId == null`, `appStoreProductId` set.
- **Business sellers** may list **physical goods** (souvenirs, crafts) and **real-world experiences** (guided tours, workshops). These are paid through the external payment provider, never IAP.
- A seller is a user with `userType == "Business"` who has created a `SellerProfile`.
- Sellers may list only `kind` `physical` | `experience` and never the Dalil-only categories `arTours`, `guides`, `subscription` (422). Seller currencies: `JOD`, `USD`, `EUR` (422 otherwise; normalised to upper case). `stock` applies to physical items only.

```
ProductKind     = "physical" | "experience" | "digital"
ProductCategory = "souvenirs" | "crafts" | "food" | "apparel" | "tours" | "workshops" | "arTours" | "guides" | "cosmetics" | "subscription"
SellerProfile   = { id, userId, storeName, bio, logoURL: String?, coverURL: String?, city: String,
                    rating: Double, reviewCount: Int, isVerified: Bool, productCount: Int, createdAt }
Product = { id, kind: ProductKind, category: ProductCategory, title, description,
            priceMinor: Int, currency: String, imageURLs: [String],
            seller: SellerSummary?,             // null for digital (Dalil-owned)
            stock: Int?,                         // physical only; null = unlimited
            appStoreProductId: String?,          // digital only
            placeId: String?, city: String?,
            rating: Double, reviewCount: Int, isActive: Bool, isOwned: Bool, // isOwned: digital entitlement held by caller
            createdAt, updatedAt }
SellerSummary = { id, storeName, logoURL: String?, isVerified: Bool }
```

### 7.2 Browse (auth optional)
| Method | Path | Query | Response |
|---|---|---|---|
| GET | `/store/config` | — | `{ checkoutEnabled: Bool, paymentProvider: String, currencies: [String] }` — `checkoutEnabled == false` while `PAYMENT_PROVIDER=disabled`: the app shows "Checkout coming soon" instead of the checkout CTA |
| GET | `/store/home` | — | `{ featured: [Product], digital: [Product], experiences: [Product], souvenirs: [Product], topSellers: [SellerProfile] }` — active products only, ≤ 10 per section: `featured` = non-digital by `rating × reviewCount` desc · `digital` = all Dalil digital items by price asc · `experiences` = newest · `souvenirs` = physical `souvenirs` + `crafts`, newest · `topSellers` by `rating × reviewCount` desc |
| GET | `/products` | `kind?`, `category?`, `sellerId?`, `city?`, `q?`, `sort?` (`newest` \| `priceAsc` \| `priceDesc` \| `rating`), `limit`, `cursor` | `Page<Product>` |
| GET | `/products/:id` | — | `Product` |
| GET | `/sellers/:id` | — | `SellerProfile` |

### 7.3 Seller (🔒, `userType == Business`, else 403)
| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/me/seller` | — | `SellerProfile` — 404 if not created yet |
| GET | `/me/seller/stats` | — | `{ activeProducts: Int, inactiveProducts: Int, openOrders: Int, revenueThisMonthMinor: Int, currency: String }` — `openOrders` = slices `paid` or `shipped`; revenue = this seller's `paid`/`shipped`/`delivered` slices created in the current calendar month (UTC), in the currency it earned most in (`JOD` when none). 404 before `PUT /me/seller` |
| PUT | `/me/seller` | `{ storeName, bio, logoURL?, coverURL?, city }` | `SellerProfile` (create or update) |
| GET | `/me/seller/products` | `limit`, `cursor` | `Page<Product>` (incl. inactive) |
| POST | `/me/seller/products` | `{ kind: "physical" \| "experience", category, title, description, priceMinor, currency, imageURLs, stock?, placeId?, city? }` | 201 `Product` — `kind: "digital"` → 422 |
| PATCH | `/me/seller/products/:id` | any subset of the above + `isActive?` | `Product` — owner only |
| DELETE | `/me/seller/products/:id` | — | 204 (soft delete: `isActive = false`) |
| GET | `/me/seller/orders` | `status?`, `limit`, `cursor` | `Page<SellerOrder>` |
| PATCH | `/me/seller/orders/:orderId` | `{ status: "shipped" \| "delivered" \| "cancelled", trackingNumber? }` | `SellerOrder` — 404 if the order has no slice of this seller; 409 for a disallowed transition; 422 for another `status` value |

```
RefundStatus = "none" | "required" | "refunded"
SellerOrder = { id /* the fulfillment (slice) id */, orderId /* the buyer's Order.id — the PATCH path parameter */,
                buyer: UserSummary? /* omitted once the buyer deleted their account → show "Deleted user" */,
                items: [OrderItem] /* this seller's lines only */, subtotalMinor, currency, status: OrderStatus,
                refundStatus: RefundStatus,
                shippingAddress: Address? /* after buyer deletion only city + country remain; fullName, phone, line1 are "" */,
                trackingNumber: String?, createdAt, updatedAt }
```
Each order has one slice per seller. Seller transitions (own slice only): `paid → shipped | delivered | cancelled`, `shipped → delivered`; cancelling restores that slice's stock; repeating the current status is idempotent (can attach a tracking number). Unpaid (`pendingPayment`) slices cannot be changed by sellers (409). The buyer's `Order.status` aggregates the slices: `refunded` when all are cancelled **and** refunded, `cancelled` when all are cancelled, `delivered`/`shipped` when all live slices are, else `paid`.

**Refunds.** Cancelling a `paid` slice (by its seller, or by the seller deleting their account) sets `refundStatus: "required"` for the slice subtotal plus its shipping share (the flat per-seller fee when the slice has physical goods). The server then asks the payment provider to refund it and sets `"refunded"` once that succeeds: `mock` refunds immediately; `disabled` (or an order paid through another provider) leaves it `"required"` for manual handling. Repeating the `cancelled` PATCH retries a pending refund. The buyer sees the open amount as `Order.refundPendingMinor`; the app shows "Refund pending" / "Refunded".

### 7.4 Cart & Checkout (🔒) — physical & experience only
```
CartItem = { product: Product, quantity: Int }
Cart     = { items: [CartItem], subtotalMinor: Int, currency: String, itemCount: Int }
Address  = { fullName, phone, line1, line2: String?, city, country /*ISO-3166 alpha-2*/, postalCode: String? }
OrderStatus = "pendingPayment" | "paid" | "shipped" | "delivered" | "cancelled" | "refunded"
OrderItem = { productId: String?, title, imageURL: String?, unitPriceMinor, quantity, sellerId: String? }
            // snapshot at checkout; productId / sellerId are omitted once the product / seller is deleted
Order    = { id, items: [OrderItem], subtotalMinor, shippingMinor, totalMinor, currency, status: OrderStatus,
             shippingAddress: Address?,
             refundPendingMinor: Int /* sum of cancelled paid slices not refunded yet (§7.3); 0 when none — always present */,
             createdAt, updatedAt }
Payment  = { provider: String, status: "requiresAction" | "succeeded" | "failed", clientSecret: String?, redirectURL: String? }
```

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/me/cart` | — | `Cart` |
| PUT | `/me/cart/items/:productId` | `{ quantity }` (0 removes) | `Cart` — 422 for digital products / over stock |
| DELETE | `/me/cart` | — | 204 |
| POST | `/me/orders` | `{ shippingAddress?, idempotencyKey: String }` | 201 `{ order: Order, payment: Payment }` — snapshot prices, reserve stock in one transaction, clear cart. `shippingAddress` required if any physical item. Single currency per cart. |
| GET | `/me/orders` | `limit`, `cursor` | `Page<Order>` |
| GET | `/me/orders/:id` | — | `Order` |
| POST | `/me/orders/:id/confirm-payment` | `{ providerReference?: String }` | `Order` — dev `mock` provider marks it `paid` (`providerReference: "fail"` simulates a decline); real providers confirm via webhook. Idempotent for paid orders |
| POST | `/webhooks/payments/:provider` | provider payload | 200 `{ received: true, duplicate: Bool }` — signature verified on the raw body (401 otherwise); redeliveries are no-ops; 404 for an unknown or disabled provider; **409 `conflict`** when the event's order cannot be resolved yet (nothing is recorded, so the provider's retry is applied later) |

- **Shipping**: a flat fee per seller whose slice contains physical goods — 2.500 JOD / 3.50 USD / 3.50 EUR; experiences never ship. `totalMinor = subtotalMinor + shippingMinor`.
- **Checkout errors**: 422 empty cart, inactive / digital product, over stock, mixed currencies, missing or invalid address; 503 `unavailable` while checkout is disabled.
- **Payment errors**: 402 `payment_failed` — declined (the order becomes `cancelled`, stock restored) or no active payment for the order (retry `POST /me/orders` with the same `idempotencyKey`); 409 `conflict` — the order is `cancelled`/`refunded` (e.g. expired) and can no longer be paid; 503 `unavailable` while checkout is disabled.
- **Webhook → order**: providers receive our order id as metadata / merchant reference when the payment is created; webhooks resolve the order by that id first, then by the stored payment reference (written by the same statement that records the created payment). An event that matches neither answers 409 instead of being swallowed.
- **Expiry**: an order still `pendingPayment` 30 minutes after checkout (`ORDER_PAYMENT_TIMEOUT_MINUTES`) is cancelled by the server and its stock restored.

Payment provider is pluggable on the server (`PAYMENT_PROVIDER` = `disabled` \| `mock` \| `tap` \| `hyperpay` \| `stripe`). v1 ships `mock` (development/test only) and `disabled` — the **production default** until a real gateway exists: the server boots, browse / cart / seller hub / StoreKit entitlements work, `POST /me/orders` and `confirm-payment` answer 503 `unavailable` ("Checkout is not available yet…"), webhooks 404, and `GET /store/config` reports `checkoutEnabled: false`. Adding a real provider is a single new file.

### 7.5 Digital purchases (🔒) — StoreKit 2
| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/me/entitlements/apple` | `{ signedTransaction: String /* JWS from StoreKit 2 */ }` | `[Entitlement]` (all of the caller's active entitlements) — server verifies the JWS signature chain (Apple Root CA G3), bundle id and environment, then grants. Idempotent per `originalTransactionId`. Errors: 422 failed verification or unknown / inactive product id · 403 the transaction's `appAccountToken` is not the caller (the app sets it to the Dalil user id when purchasing) · 409 already granted to another account · 503 `unavailable` Apple could not be reached (retry) |
| GET | `/me/entitlements` | — | `[Entitlement]` |

```
Entitlement = { productId /* Dalil product id */, appStoreProductId, originalTransactionId, purchasedAt, expiresAt: String? }
```

`GET /me/entitlements` and `Product.isOwned` count only non-revoked, non-expired entitlements; renewals extend `expiresAt`.

### 7.6 Canonical App Store catalog
The migration `supabase/migrations/20261120002000_reference_data.sql` is the source of truth; `Dalil/Resources/Dalil.storekit`, the iOS in-memory `CommerceSampleData` and `PreviewAppStoreClient` mirror it (checked by `DalilTests/ContractTests`). Database prices are display-only (JOD); the charged price is App Store Connect's (`.storekit` locally).

| App Store product id | Category | Type | Display (JOD) | `.storekit` (USD) |
|---|---|---|---|---|
| `com.dalil.ar.petra.premium` | `arTours` | non-consumable | 2.990 | 3.99 |
| `com.dalil.ar.jerash.premium` | `arTours` | non-consumable | 2.490 | 3.49 |
| `com.dalil.guide.amman.food` | `guides` | non-consumable | 1.990 | 2.99 |
| `com.dalil.guide.wadirum.nightsky` | `guides` | non-consumable | 1.490 | 1.99 |
| `com.dalil.cosmetic.frame.golden` | `cosmetics` | non-consumable | 0.990 | 1.49 |
| `com.dalil.pro.monthly` | `subscription` | auto-renewable, 1 month (group "Dalil Pro") | 3.990 | 5.99 |

---

## 8. Dev seed (local only)
`supabase/seeds/01_core.sql` creates demo accounts (local only, never on the live project): `traveler@dalil.dev` (Traveler) and `business@dalil.dev` (Business, seller "Wadi Musa Silver Workshop", id `db43f9ba-d2de-414a-9006-611fe001458a`), plus `madaba@`, `deadsea@`, `wadirum@dalil.dev`; password `DalilDemo123!` for all. The iOS in-memory sample data uses the same traveler / business credentials.
