# iOS integration

How the app talks to Supabase. Source: `supabase/NOTES_IOS.md` and the code in `Dalil/Data/Supabase/`,
`Dalil/Data/Repositories/Supabase/`, `Dalil/Data/DTOs/`, `Dalil/Data/Mappers/`, `Dalil/Config/`.

The app uses **supabase-swift 2.55.7** (product `Supabase`). Screens, ViewModels, Services and the
repository protocols did not change; only the repository implementations, the auth service and the
composition root did. The old `APIClient`, `TokenRefresher` and `KeychainTokenStore` are gone.

## Configuration

```
Config/*.xcconfig  →  Info.plist ($(SUPABASE_URL), $(SUPABASE_PUBLISHABLE_KEY), $(GOOGLE_CLIENT_ID))  →  AppConfig
```

| Key | Debug | Release | Where to set the real value |
|---|---|---|---|
| `SUPABASE_URL` | `http://127.0.0.1:54321` (local stack) | empty | `Config/Secrets.xcconfig` (git-ignored): `https:/$()/<ref>.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | empty | empty | `Secrets.xcconfig`: the publishable / anon key |
| `GOOGLE_CLIENT_ID` | iOS OAuth client id | same | `Debug` / `Release.xcconfig`, override in `Secrets.xcconfig` |

- `AppConfig(infoDictionary:)` treats empty values and unexpanded `$(VAR)` as "not set". If the URL or the
  key is missing, `AppContainer.live` falls back to `inMemory()` (sample data).
- Only the publishable key ships. The service role key is never in the app; RLS decides what the key may do.
- The old `API_BASE_URL` line is unused.

## Client setup

`SupabaseClientFactory.make(_:)` builds **one** `SupabaseClient` that every `Supabase*Repository` shares:

```swift
SupabaseClient(
  supabaseURL: config.url,
  supabaseKey: config.publishableKey,
  options: SupabaseClientOptions(
    db: .init(decoder: JSONCoding.makeDecoder()),
    auth: .init(autoRefreshToken: true, emitLocalSessionAsInitialSession: true),  // Keychain storage
    global: .init(session: session),
    functions: .init(decoder: JSONCoding.makeDecoder())
  )
)
```

`AppContainer.supabase(client:projectURL:...)` injects it into the repositories (same protocols as the
`InMemory*` twins). `client.currentUserId()` returns the session user id lower-cased (and refreshes an
expired session; signed out → `unauthorized`).

## Repository → Supabase mapping

| Repository method | Supabase call |
|---|---|
| `SupabaseUserRepository.me` | `profiles?select=<explicit columns>&id=eq.<uid>` + `user_settings?user_id=eq.<uid>` in parallel; email from the session |
| `.updateMe` | `PATCH profiles` (`display_name, bio, avatar_path`, `return=minimal`), `PATCH user_settings` (six settings), then `me()` |
| `.deleteMe` | Edge Function `delete-account` (POST, no body, 204) |
| `.summary` | `profiles?select=id,display_name,avatar_path,level&id=eq.x` |
| `SupabasePlaceRepository.list` | `rpc/search_places` (`p_q, p_category, p_limit, p_cursor_created_at, p_cursor_id`) |
| `.trending` / `.get` | `places?order=popularity.desc,id.desc&limit=n` / `places?id=eq.x` |
| `SupabaseARExperienceRepository.getByPlace` | `ar_experiences?place_id=eq.x` (none → `notFound`) |
| `SupabasePostRepository.list` | `rpc/list_posts` (filters, `p_sort`, keyset incl. `p_cursor_score` / `p_window_end` for trending) |
| `.get` | `posts_feed?id=eq.x` |
| `.create` / `.update` / `.delete` | `INSERT` / `PATCH` / `DELETE posts` (`select=id`), then `posts_feed` for the full row |
| `.setLiked` | `rpc/like_post` / `rpc/unlike_post` (`p_post_id`) |
| `SupabaseAchievementRepository` | `achievements?order=xp_reward,title`; `user_achievements?select=earned_at,achievement_id,achievements(...)&user_id=eq.<uid>&order=earned_at.desc,achievement_id.desc` |
| `SupabaseUploadRepository.upload` | Storage upload to `<bucket>/<uid>/<uuid>.<ext>` (`avatars`, `post-images`, `product-images`), returns the public URL |
| `SupabaseStoreRepository.config` | `rpc/store_config` |
| `.home` | 5 parallel selects (limit 10): active products by `popularity`; digital by `price_minor`; experiences and physical by newest; `seller_profiles` by `popularity` |
| `.products` | `products?select=...,is_owned,seller:seller_profiles(...)&is_active=eq.true` + `kind` / `category` / `seller_id` / `city=ilike` / `search_vector=fts(simple).<term>:*` filters, keyset via `or=(...)` |
| `.product` / `.seller` | `products?id=eq.x` / `seller_profiles?select=...,product_count&id=eq.x` |
| `SupabaseSellerRepository.myProfile` / `.upsertProfile` | `seller_profiles?user_id=eq.<uid>` / upsert `on_conflict=user_id` (no `user_id` in the body) |
| `.myProducts` | `products?select=...,seller:seller_profiles!inner(...,user_id)&seller.user_id=eq.<uid>`, newest keyset |
| `.createProduct` / `.updateProduct` / `.deleteProduct` | `INSERT products` (own `seller_id`) / `PATCH products` / `PATCH is_active=false` |
| `.orders` / `.updateOrder` / `.stats` | `rpc/seller_orders` (its own opaque cursor, passed through) / `rpc/seller_update_order` / `rpc/seller_stats` |
| `SupabaseCartRepository` | `cart_items?select=quantity,created_at,product:products(...)&user_id=eq.<uid>&order=created_at,product_id`; upsert `on_conflict=user_id,product_id`; delete for quantity 0 and for clear |
| `SupabaseOrderRepository.create` | Edge Function `checkout` (`{ shippingAddress?, idempotencyKey }` → `{ order, payment }`) |
| `.confirmPayment` | Edge Function `checkout/orders/<id>/confirm-payment` (`{ providerReference? }`) |
| `.list` / `.get` | `orders?select=...,refund_pending_minor,order_items(...)&buyer_id=eq.<uid>` newest keyset / `rpc/my_order` |
| `SupabaseEntitlementRepository` | Edge Function `apple-entitlements` (`{ signedTransaction }`) / `active_entitlements?user_id=eq.<uid>` |
| `SupabaseAuthRepository` | `signUp(data: {displayName, userType})`, `signIn(email:password:)`, `signInWithIdToken` (Apple / Google + nonce), `rpc/set_user_type`, `signOut(scope: .local)` |

Explicit `eq("user_id", <uid>)` filters are redundant with RLS, but they let Postgres use the index
directly and make the intent obvious.

## Rows, DTOs and media

- **Rows** are snake_case DTOs with `CodingKeys` and a `static let columns` select list (`Data/DTOs/*`).
  `profiles` is never selected with `*` (the `role` column is not granted, see
  [AUTH_AND_RLS.md](AUTH_AND_RLS.md#why-select--on-profiles-fails)).
- **RPC and Edge Function JSON** is camelCase API JSON and reuses the API DTOs (`CommerceDTOs.swift`).
- **Timestamps** stay `String` in row DTOs so keyset cursors keep Postgres' microseconds; mappers parse
  them with `PostgresTimestamp` (and normalise `+00:00` to `Z`).
- **Media**: rows store Storage paths. `StorageMedia` turns `<uid>/x.jpg` into
  `<SUPABASE_URL>/storage/v1/object/public/<bucket>/<path>` when reading, and the app's own public URLs back
  into paths when writing. Asset-catalog names (`petra-monastery-above`) and absolute URLs pass through unchanged.

## Auth flow

1. **Session**: supabase-swift keeps it in the Keychain and refreshes the 15-minute access token.
2. **Launch**: `RemoteAuthService` checks for a stored session and loads the profile. Only `unauthorized`
   signs out; offline shows the cached profile and retries. A `signedOut` / `userDeleted` auth event signs out.
3. **Email sign-up**: `signUp(email:password:data: { displayName, userType })`. The `handle_new_user` trigger
   creates the profile. Confirmations are on, so there is no session yet; the app tells the user to open
   the emailed link.
4. **Apple**: `sha256(nonce)` goes on the `ASAuthorizationAppleIDRequest`, then
   `signInWithIdToken(.apple, idToken, nonce: raw)`. Apple's one-time full name is written to `profiles.display_name`.
5. **Google**: GoogleSignIn with `nonce: sha256(nonce)`, then `signInWithIdToken(.google, idToken, accessToken, nonce: raw)`.
6. **Business on first social sign-in**: `rpc/set_user_type('Business')`. If it fails the session is dropped
   so a retry re-sends it. Traveler is the default and is not sent.
7. **Sign-out**: `signOut(scope: .local)` (this device only). **Deletion**: `delete-account`, then local sign-out.
8. **StoreKit**: `appAccountToken` = the Supabase user id on every purchase; the JWS goes to `apple-entitlements`.

## Cursors

The API contract wants opaque `nextCursor` strings. The SQL takes explicit keyset values, so the app
builds the cursor itself:

- `KeysetCursor` encodes the last row's sort-key values as **base64url JSON** (`CreatedAtCursor`,
  `PostsCursor { sort, createdAt, id, score?, windowEnd? }`, `ProductsCursor { sort, value, id }`).
- `KeysetPage` fetches one extra "probe" row (page size capped at 49, so page + probe ≤ 50); `nextCursor`
  is nil exactly on the last page.
- A cursor from another sort is rejected locally (`validation`, "This list is out of date. Pull to refresh.")
  before any request; garbage cursors too.
- Plain-table lists (orders, my products, store products) send the keyset as a PostgREST `or` filter,
  e.g. `or=(created_at.lt.<ts>,and(created_at.eq.<ts>,id.lt.<id>))`.
- `seller_orders` has its own server-made opaque cursor, passed through unchanged.

## Error mapping

`withDataErrors { }` wraps every call and `SupabaseErrorMapper` turns errors into the app's `DataError`:

| Source | Becomes |
|---|---|
| PostgREST `PT<status>` with `hint` (Store SQL) | `APIError.map(code: hint, status:, reason: message)` |
| `PGRST116` (`.single()` matched no row), `P0002` | `notFound` |
| `PGRST301`–`303` (JWT problems) | `unauthorized` |
| `42501` | `forbidden`, or `unauthorized` when the message says "Sign in required." |
| `23505` | `conflict` |
| `22023`, `23514`, `23503`, `23502`, `22001`, `22P02`, `22007`, `22008`, any `PGRST1xx` | `validation(message)` |
| Edge Function HTTP error with `{ error, code, reason }` | `APIError.map(status:data:)` |
| Auth `invalid_credentials`, `session_not_found`, `refresh_token_not_found`, ... | `unauthorized` |
| Auth `email_exists`, `user_already_exists` | `conflict` |
| Auth `email_not_confirmed` | `validation` ("Confirm your email address first...") |
| `URLError` / `DecodingError` | `network` / `decoding` |

Note that RLS denials on update / delete are **not** errors: they affect 0 rows. Repositories that need a
row back use `.select("id").single()`, so "not yours" surfaces as `PGRST116` → `notFound`.

## Uploads

`SupabaseUploadRepository.upload` checks the 10 MB limit, then uploads to
`<bucket>/<auth uid>/<uuid>.<jpg|png|heic>` with `upsert: false` and returns `getPublicURL`. Storage RLS
requires the first folder to be the caller's id. When the URL is later saved (`avatar_path`, `image_paths`,
seller / product images), `StorageMedia.storedValue` strips the public prefix back to the path, which is
what the check constraints and the `normalize_post` trigger expect.

Bucket per kind: avatar → `avatars`, post → `post-images`, product → `product-images`. The
`product-images` bucket comes from migration `20261120002020`: only users whose app role is `business`
(or `admin`) may upload there, under their own `<uid>/` folder, so a Traveler's product upload gets 403.

## Open items (from the iOS side)

- Product search uses the `search_vector` prefix full-text only; the Arabic trigram infix match that places
  and posts have would need a `search_products` RPC.
- Auth email deep links are not handled: `com.eightbitbiss.Dalil://login-callback` is in
  `config.toml` but the app does not register the scheme or call `auth.session(from:)`. Confirmation links
  land on `SITE_URL`.
- `LiveSupabaseIntegrationTests` targets the seeded local stack but has not run yet (no Docker / CLI on the
  porting machine) and does not cover account deletion.
- Order lines (`order_items`) in the order list are ordered like `my_order` (`order_items.order=created_at,title,id`).
- The temporary demo state (in-memory starts signed in; the sign-in cover in `RootScreen` is commented out)
  is unchanged.
