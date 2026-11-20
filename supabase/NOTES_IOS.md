# iOS app on Supabase: notes for the docs

The app's data layer now talks to Supabase through supabase-swift (2.55.7, product `Supabase`) and no
longer to the Vapor API. Screens, ViewModels, Services and repository protocols are unchanged; only the
repository implementations, the auth service and the composition root changed.

## Wiring

- `Config/*.xcconfig` → `Info.plist` → `AppConfig.supabase` (`SUPABASE_URL` + `SUPABASE_PUBLISHABLE_KEY`).
  If either is empty, `AppContainer.live` falls back to `inMemory()` (sample data), exactly as before.
- `Debug.xcconfig`: `SUPABASE_URL = http://127.0.0.1:54321`, key empty. Real values go in the git-ignored
  `Config/Secrets.xcconfig` (`.gitignore` already lists it). `Release.xcconfig`: both empty.
- `AppContainer.supabase(client:projectURL:…)` builds one `SupabaseClient` (`Data/Supabase/SupabaseClientFactory.swift`)
  and injects it into every `Supabase*Repository` (`Data/Repositories/Supabase/`). They conform to the same
  protocols as the `InMemory*` twins.
- The app ships only the publishable (anon) key. No service_role key anywhere.

## Repository → Supabase

| Repository method | Supabase call |
|---|---|
| `SupabaseUserRepository.me` | `profiles?select=<explicit columns>&id=eq.<uid>` + `user_settings?user_id=eq.<uid>` (parallel); email from the auth session |
| `.updateMe` | `PATCH profiles` (`display_name, bio, avatar_path`), `PATCH user_settings` (all six settings), then `me()` |
| `.deleteMe` | Edge Function `delete-account` (POST, user JWT, no body, 204) |
| `.summary` | `profiles?select=id,display_name,avatar_path,level` |
| `SupabasePlaceRepository.list` | `rpc/search_places` (`p_q, p_category, p_limit, p_cursor_created_at, p_cursor_id`) |
| `.trending` / `.get` | `places?order=popularity.desc,id.desc&limit=n` / `places?id=eq.x` (`.single()`) |
| `SupabaseARExperienceRepository.getByPlace` | `ar_experiences?place_id=eq.x` (`.single()`, none → `notFound`) |
| `SupabasePostRepository.list` | `rpc/list_posts` (filters, `p_sort`, keyset + `p_cursor_score` / `p_window_end` for trending) |
| `.get` | `posts_feed?id=eq.x` |
| `.create` / `.update` / `.delete` | `INSERT` / `PATCH` / `DELETE posts` (`select=id`), then `posts_feed` for the full row |
| `.setLiked` | `rpc/like_post` / `rpc/unlike_post` (`p_post_id`) |
| `SupabaseAchievementRepository` | `achievements?order=xp_reward,title`; `user_achievements?select=earned_at,achievement_id,achievements(...)&user_id=eq.<uid>` |
| `SupabaseUploadRepository.upload` | Storage upload to `<bucket>/<uid>/<uuid>.<ext>` (`avatars`, `post-images`, `product-images`), returns `getPublicURL` |
| `SupabaseStoreRepository.config` | `rpc/store_config` |
| `.home` | 5 parallel queries: active non-digital by `popularity`; digital by `price_minor`; experiences / souvenirs+crafts by newest; `seller_profiles` by `popularity` (all limit 10) |
| `.products` | `products?select=...,is_owned,seller:seller_profiles(...)&is_active=eq.true` + `kind`/`category`/`seller_id`/`city=ilike`/`search_vector=fts(simple).term:*` filters, keyset via `or=(key.op."v",and(key.eq."v",id.op.id))` |
| `.product` / `.seller` | `products?id=eq.x` / `seller_profiles?select=...,product_count&id=eq.x` |
| `SupabaseSellerRepository.myProfile` / `.upsertProfile` | `seller_profiles?user_id=eq.<uid>` / upsert `on_conflict=user_id` (no `user_id` in the body) |
| `.myProducts` | `products?select=...,seller:seller_profiles!inner(...,user_id)&seller.user_id=eq.<uid>`, newest keyset |
| `.createProduct` / `.updateProduct` / `.deleteProduct` | `INSERT products` (own `seller_id`) / `PATCH products` / `PATCH is_active=false` (soft delete) |
| `.orders` / `.updateOrder` / `.stats` | `rpc/seller_orders` (its own opaque cursor, passed through) / `rpc/seller_update_order` / `rpc/seller_stats` |
| `SupabaseCartRepository` | `cart_items?select=quantity,created_at,product:products(...)&user_id=eq.<uid>`; upsert `on_conflict=user_id,product_id`; delete for 0 / clear |
| `SupabaseOrderRepository.create` | Edge Function `checkout` (`{ shippingAddress?, idempotencyKey }` → `{ order, payment }`) |
| `.confirmPayment` | Edge Function `checkout/orders/<id>/confirm-payment` (`{ providerReference? }`) |
| `.list` / `.get` | `orders?select=...,refund_pending_minor,order_items(...)&buyer_id=eq.<uid>` (newest keyset) / `rpc/my_order` |
| `SupabaseEntitlementRepository` | Edge Function `apple-entitlements` (`{ signedTransaction }`) / `active_entitlements?user_id=eq.<uid>` |
| `SupabaseAuthRepository` | `signUp(data: {displayName, userType})`, `signIn(email:password:)`, `signInWithIdToken` (Apple / Google + nonce), `rpc/set_user_type`, `signOut(scope: .local)` |

## Conventions in the app

- **Rows**: snake_case DTOs with `CodingKeys` and a `static let columns` select list (`Data/DTOs/*`). `profiles` is never
  selected with `*`. Timestamps stay `String` in rows so keyset cursors keep Postgres' microseconds; mappers parse
  them (`PostgresTimestamp`). RPC / function JSON (camelCase) reuses the API DTOs (`CommerceDTOs.swift`).
- **Media**: rows store Storage paths. `StorageMedia` turns `<uid>/x.jpg` into
  `<SUPABASE_URL>/storage/v1/object/public/<bucket>/<path>` when reading, and our public URLs back into paths when
  writing. Asset-catalog names (`petra5`) and absolute URLs pass through. Product / seller / order-line images use
  bucket `product-images`.
- **Cursors**: the last row's sort-key values as base64url JSON (`KeysetCursor`, `CreatedAtCursor`, `PostsCursor`,
  `ProductsCursor`). Repositories fetch one probe row more than the page (`KeysetPage`), so `nextCursor` is `nil`
  exactly on the last page. A cursor from another sort is rejected (`validation`) before any request.
- **Errors** (`SupabaseErrorMapper`): `PT<status>` + `hint` (Store SQL) → `APIError.map(code:status:reason:)`;
  `PGRST116`/`P0002` → `notFound`; `42501` → `forbidden` (or `unauthorized` for "Sign in required."); `23505` →
  `conflict`; `22023`/`23514`/`23503`/`22P02`… and `PGRST1xx` → `validation(message)`; Edge Function
  `{ error, code, reason }` bodies → `APIError.map(status:data:)`; Auth `invalid_credentials` /
  `refresh_token_not_found` / `session_not_found` → `unauthorized`, `email_exists` → `conflict`,
  `email_not_confirmed` → `validation`; `URLError` → `network`; `DecodingError` → `decoding`.

## Auth flow

1. Session: supabase-swift persists it in the Keychain and refreshes it. `TokenRefresher`, `KeychainTokenStore`
   and `APIClient` were removed.
2. Launch: `RemoteAuthService` checks for a stored session and loads the profile. Only `unauthorized` signs out.
   Offline shows the cached profile (`FileSessionUserCache`) and retries with backoff / on foreground. A
   `signedOut` / `userDeleted` auth event (refresh token revoked elsewhere) signs out.
3. Email sign-up: metadata `{ displayName, userType }`. Confirmations are on, so there is no session yet and the
   app shows "Account created. Open the link we emailed you…" (`AuthError.emailConfirmationRequired`).
4. Apple: `AuthViewModel.prepareAppleRequest()` puts `sha256(nonce)` on the `ASAuthorizationAppleIDRequest`, and
   `signInWithIdToken(.apple, idToken, nonce: raw)`. Apple's one-time full name is written to `profiles.display_name`.
5. Google: GoogleSignIn 9 `signIn(withPresenting:hint:additionalScopes:nonce: sha256(nonce))`, then
   `signInWithIdToken(.google, idToken, accessToken, nonce: raw)`.
6. A first social sign-in that picked Business calls `rpc/set_user_type('Business')`. If that fails, the session is
   dropped so a retry re-sends it. Traveler is the default and is not sent.
7. Sign-out: `signOut(scope: .local)` (this device only). Deletion: `delete-account`, then local sign-out.
8. StoreKit: `appAccountToken` = the Supabase user id (already passed from `ProductDetailScreen`), and the JWS goes to `apple-entitlements`.

## Not wired / open

- **`product-images` bucket does not exist** in the migrations (only a comment in `20261120000600_storage.sql` says
  the Store owns it). Seller logo / cover / listing uploads fail until a migration creates it, with owner-folder
  policies like `avatars` and `post-images`.
- Product text search uses the `search_vector` prefix FTS only. The trigram infix match that `search_places` /
  `list_posts` add for Arabic needs a `search_products` RPC.
- No deep link handling for Auth emails (confirmation / password reset). `additional_redirect_urls` lists
  `com.eightbitbiss.Dalil://login-callback`, but the app does not register that scheme or call `auth.session(from:)`.
  Confirmation links currently land on `SITE_URL`.
- `LiveSupabaseIntegrationTests` is written against the seeded local stack but has not run (no Docker / Supabase
  CLI on the machine that did the port). It uses the seeded accounts and does not exercise account deletion.
- Order list lines (`order_items`) come back in no guaranteed order.
- The temporary demo state (`AppContainer.inMemory()` starts signed in, the sign-in `fullScreenCover` in
  `RootScreen` is commented out) is unchanged. It is the owner's decision.

## Manual steps for the owner

1. `Config/Secrets.xcconfig`: `SUPABASE_URL = https:/$()/<ref>.supabase.co` and `SUPABASE_PUBLISHABLE_KEY = <anon key>`
   (or the local values from `supabase status`). Your existing `API_BASE_URL =` line there is now unused.
2. Supabase Auth → Apple: client ID(s) = `com.eightbitbiss.Dalil` (the bundle id; a Services ID is only needed for a
   web flow). Keep the nonce check on.
3. Supabase Auth → Google: client IDs must include the iOS client
   `364982276746-955om5tv9g3nghejjbgku45rj6vinoe3.apps.googleusercontent.com` (and the web client if one is used for
   the secret). The app sends a nonce, so `skip_nonce_check` can stay `false`.
4. Info.plist already has the Google reversed-client-id URL scheme. No URL scheme is needed for the native Apple /
   Google id-token flows. Add `com.eightbitbiss.Dalil` as a URL scheme only when email deep links get wired.
5. Create the `product-images` bucket (migration) before sellers upload images.
6. Deploy `delete-account`, `checkout` and `apple-entitlements` with JWT verification on (`config.toml` already lists them).
