# Dalil API — v1 Contract

> **Source of truth** shared by the server (`server/`, Vapor) and the iOS app (`Dalil/Data/`).
> Change this file first, then both sides. Anything not written here is not part of the API.

## 0. Conventions

| Topic | Rule |
|---|---|
| Base URL | `{API_BASE_URL}/v1` — local dev `http://localhost:8080/v1` |
| Format | JSON, UTF-8. Keys are **camelCase**. |
| IDs | UUID strings (lowercase). |
| Dates | ISO-8601 with timezone, e.g. `2026-11-03T10:15:00Z`. |
| Money | `priceMinor: Int` in the currency's minor unit + `currency: String` (ISO-4217). Default currency `JOD` (1 JOD = 1000 minor units). Never use floating point for money. |
| Auth | `Authorization: Bearer <accessToken>` on every endpoint marked 🔒. |
| Pagination | Request `?limit=20&cursor=<opaque>` (limit max 50). Response `Page<T>` = `{ "items": [T], "nextCursor": String? }`. `nextCursor == null` → last page. Keyset on `(createdAt desc, id desc)`. |
| Errors | Non-2xx body: `{ "error": true, "code": String, "reason": String }`. `code` ∈ `bad_request`, `unauthorized`, `forbidden`, `not_found`, `conflict`, `validation_failed`, `payment_failed`, `internal`. |
| Status codes | 200 OK · 201 Created · 204 No Content · 400 · 401 (missing/expired token → client refreshes once) · 403 · 404 · 409 · 422 · 500 |

---

## 1. Auth

Access token: JWT (HS256), 15 min, claims `sub` (user id), `exp`, `iat`, `typ: "access"`, `role` (`traveler` | `business` | `admin`).
Refresh token: opaque random 256-bit string, 30 days, stored **hashed** server-side, **rotated** on every refresh (old one revoked; reuse of a revoked token revokes the whole family).

```
AuthResponse = { accessToken: String, refreshToken: String, expiresIn: Int /*seconds*/, user: User }
```

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/auth/register` | `{ email, password, displayName, userType }` | 201 `AuthResponse` — 409 `conflict` if email taken, 422 if password < 8 chars |
| POST | `/auth/login` | `{ email, password }` | 200 `AuthResponse` — 401 on bad credentials |
| POST | `/auth/apple` | `{ identityToken, displayName?, userType? }` | 200 `AuthResponse` — server verifies token with Apple JWKS, `aud` = iOS bundle id |
| POST | `/auth/google` | `{ idToken, userType? }` | 200 `AuthResponse` — server verifies token with Google JWKS, `aud` = iOS client id |
| POST | `/auth/refresh` | `{ refreshToken }` | 200 `AuthResponse` |
| POST | `/auth/logout` | `{ refreshToken }` | 204 |

Apple/Google: first sign-in creates the user (linking by verified email if a user already exists); `userType` defaults to `Traveler`.

---

## 2. Users 🔒

```
UserType   = "Traveler" | "Business"
UserStats  = { level: Int, currentXP: Int, currentTitle: String, stampsCollected: Int, placesVisited: Int }
UserSettings = { notificationsEnabled, emailNotifications, pushNotifications, locationSharing: Bool, language: String, isDarkTheme: Bool }
User       = { id, email, userType, displayName, bio, avatarURL: String?, stats: UserStats, settings: UserSettings, createdAt, updatedAt }
UserSummary = { id, displayName, avatarURL: String?, level: Int }
```

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/me` | — | `User` |
| PATCH | `/me` | `{ displayName?, bio?, avatarURL?, settings? }` | `User` |
| DELETE | `/me` | — | 204 — deletes account and all owned data (App Store guideline 5.1.1(v)) |
| GET | `/users/:id` | — | `UserSummary` |
| GET | `/me/achievements` | — | `[Achievement]` |

---

## 3. Places & AR (public, no auth)

```
PlaceCategory = "historical" | "cultural" | "natural" | "religious" | "entertainment" | "food" | "shopping"
GeoLocation  = { latitude: Double, longitude: Double, address: String, city: String }
DaySchedule  = { isOpen: Bool, openTime: String?, closeTime: String? }       // "09:00"
OpeningHours = { monday…sunday: DaySchedule }
Place = { id, name, subtitle, description, location: GeoLocation, category: PlaceCategory,
          images: [String], rating: Double, reviewCount: Int, keyFacts: [String],
          openingHours: OpeningHours, pricing: Int, accessibility: Bool, createdAt, updatedAt }
```

| Method | Path | Query | Response |
|---|---|---|---|
| GET | `/places` | `category?`, `q?` (full-text), `limit`, `cursor` | `Page<Place>` |
| GET | `/places/trending` | `limit?` (default 10) | `[Place]` — ordered by `rating * reviewCount` desc |
| GET | `/places/:id` | — | `Place` |
| GET | `/places/:id/ar-experience` | — | `ARExperience` (shape mirrors `Dalil/Models/ARExperience.swift`) |

Places are admin-managed (seed / migrations) in v1.

---

## 4. Posts

```
PostCategory = "trending" | "historical" | "food" | "culture" | "adventure" | "personal"
Post = { id, author: UserSummary, title: String?, text: String, hashtags: [String], category: PostCategory,
         placeId: String?, placeName: String?, location: String?, imageURLs: [String],
         likesCount: Int, likedByMe: Bool, createdAt, updatedAt }
```

| Method | Path | Body / Query | Response |
|---|---|---|---|
| GET | `/posts` | `category?`, `placeId?`, `authorId?`, `limit`, `cursor` | `Page<Post>` — auth optional (`likedByMe` false when anonymous) |
| GET | `/posts/:id` | — | `Post` |
| POST 🔒 | `/posts` | `{ title?, text, hashtags, category, placeId?, location?, imageURLs }` | 201 `Post` — `text` ≤ 500 chars, ≤ 4 images, text or image required |
| PATCH 🔒 | `/posts/:id` | `{ title?, text?, hashtags?, category?, location? }` | `Post` — author only (403) |
| DELETE 🔒 | `/posts/:id` | — | 204 — author only |
| PUT 🔒 | `/posts/:id/like` | — | `{ likesCount: Int, likedByMe: true }` — idempotent |
| DELETE 🔒 | `/posts/:id/like` | — | `{ likesCount: Int, likedByMe: false }` — idempotent |

`likesCount` is maintained by the database (trigger or count in the same transaction), never read-modify-write.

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
| GET | `/store/home` | — | `{ featured: [Product], digital: [Product], experiences: [Product], souvenirs: [Product], topSellers: [SellerProfile] }` |
| GET | `/products` | `kind?`, `category?`, `sellerId?`, `city?`, `q?`, `sort?` (`newest` \| `priceAsc` \| `priceDesc` \| `rating`), `limit`, `cursor` | `Page<Product>` |
| GET | `/products/:id` | — | `Product` |
| GET | `/sellers/:id` | — | `SellerProfile` |

### 7.3 Seller (🔒, `userType == Business`, else 403)
| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/me/seller` | — | `SellerProfile` — 404 if not created yet |
| PUT | `/me/seller` | `{ storeName, bio, logoURL?, coverURL?, city }` | `SellerProfile` (create or update) |
| GET | `/me/seller/products` | `limit`, `cursor` | `Page<Product>` (incl. inactive) |
| POST | `/me/seller/products` | `{ kind: "physical" \| "experience", category, title, description, priceMinor, currency, imageURLs, stock?, placeId?, city? }` | 201 `Product` — `kind: "digital"` → 422 |
| PATCH | `/me/seller/products/:id` | any subset of the above + `isActive?` | `Product` — owner only |
| DELETE | `/me/seller/products/:id` | — | 204 (soft delete: `isActive = false`) |
| GET | `/me/seller/orders` | `status?`, `limit`, `cursor` | `Page<SellerOrder>` |
| PATCH | `/me/seller/orders/:orderId` | `{ status: "shipped" \| "delivered" \| "cancelled", trackingNumber? }` | `SellerOrder` |

```
SellerOrder = { id, orderId, buyer: UserSummary, items: [OrderItem], subtotalMinor, currency, status: OrderStatus,
                shippingAddress: Address?, trackingNumber: String?, createdAt, updatedAt }
```

### 7.4 Cart & Checkout (🔒) — physical & experience only
```
CartItem = { product: Product, quantity: Int }
Cart     = { items: [CartItem], subtotalMinor: Int, currency: String, itemCount: Int }
Address  = { fullName, phone, line1, line2: String?, city, country /*ISO-3166 alpha-2*/, postalCode: String? }
OrderStatus = "pendingPayment" | "paid" | "shipped" | "delivered" | "cancelled" | "refunded"
OrderItem = { productId, title, imageURL: String?, unitPriceMinor, quantity, sellerId }
Order    = { id, items: [OrderItem], subtotalMinor, shippingMinor, totalMinor, currency, status: OrderStatus,
             shippingAddress: Address?, createdAt, updatedAt }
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
| POST | `/me/orders/:id/confirm-payment` | `{ providerReference?: String }` | `Order` — dev `mock` provider marks it `paid`; real providers confirm via webhook |
| POST | `/webhooks/payments/:provider` | provider payload | 200 — signature verified |

Payment provider is pluggable on the server (`PAYMENT_PROVIDER` = `mock` \| `tap` \| `hyperpay` \| `stripe`). v1 ships `mock` only; the interface must make adding a real provider a single new file.

### 7.5 Digital purchases (🔒) — StoreKit 2
| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/me/entitlements/apple` | `{ signedTransaction: String /* JWS from StoreKit 2 */ }` | `[Entitlement]` — server verifies the JWS signature chain (Apple root CA), bundle id and product id, then grants. Idempotent per `originalTransactionId`. |
| GET | `/me/entitlements` | — | `[Entitlement]` |

```
Entitlement = { productId /* Dalil product id */, appStoreProductId, originalTransactionId, purchasedAt, expiresAt: String? }
```
