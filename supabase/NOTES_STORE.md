# Store on Supabase: notes for the docs

Port of `server/Sources/App/Features/Store` (API.md §7) to Postgres + Edge Functions. Money is
integer minor units (`*_minor bigint`) + ISO-4217 currency, exactly like the server and API.md
(1 JOD = 1000). Errors: SQL raises SQLSTATE `PT<http status>` with `hint` = the API error code
(`private.raise_api`), so PostgREST answers with that status and Edge Functions return
`{ error: true, code, reason }`.

## Files

| File | Concern |
|---|---|
| `migrations/20261120001000_store_settings_and_helpers.sql` | `private.store_settings`, `store_currencies`, `raise_api`, `iso`, `normalize_address`, `store_config()` |
| `migrations/20261120001010_store_seller_profiles.sql` | `seller_profiles` + RLS |
| `migrations/20261120001020_store_products.sql` | `products`, compliance CHECKs, validation trigger, `product_count()` |
| `migrations/20261120001030_store_cart.sql` | `cart_items` + validation trigger (no digital, stock, one currency) |
| `migrations/20261120001040_store_orders.sql` | `orders`, `order_items`, `order_fulfillments`, guard triggers (state machine, immutability), JSON builders |
| `migrations/20261120001050_store_order_transitions.sql` | `OrderStateMachine` / `OrderTransitions`: pay, cancel, slice updates, stock restore, refunds |
| `migrations/20261120001060_store_checkout.sql` | `checkout()` (atomic), `my_order()` |
| `migrations/20261120001070_store_seller_rpcs.sql` | `seller_orders()`, `seller_update_order()`, `seller_stats()` |
| `migrations/20261120001080_store_payments.sql` | `private.payment_events` + service-role payment RPCs |
| `migrations/20261120001090_store_entitlements.sql` | `entitlements`, `active_entitlements` view, `is_owned()`, App Store logs + RPCs |
| `migrations/20261120001100_store_pending_order_expiry.sql` | `private.expire_pending_orders()` + guarded pg_cron job |
| `migrations/20261120001110_store_account_deletion.sql` | `BEFORE DELETE` trigger on `public.profiles` |
| `migrations/20261120002000_reference_data.sql` | 6-product App Store catalog + achievements catalog (reference data, also on hosted) |
| `migrations/20261120002010_delete_account_via_function.sql` | Revokes `delete_my_account()` from clients |
| `seeds/02_store.sql` | Section 1: links the catalog to seeded places. Section 2: demo marketplace (dev only) |
| `tests/store_rls_test.sql` | 111 assertions, run in a rolled-back transaction |
| `functions/**` | Edge Functions, see `functions/README.md` |

## Tables

| Table | Purpose | Client access (RLS) |
|---|---|---|
| `public.store_currencies` | JOD / USD / EUR, minor digits, flat shipping fee per seller (2500 / 350 / 350) | select: everyone |
| `public.seller_profiles` | One storefront per Business user. `rating`, `review_count`, `is_verified` Dalil-owned; `popularity` generated | select: everyone. insert / update: own row, `role = business`, columns `store_name, bio, logo_url, cover_url, city` |
| `public.products` | Digital (Dalil, IAP) + seller physical / experience. CHECKs: digital ⇔ no seller + App Store id; non-digital ⇒ seller, no App Store id, no Dalil-only category; stock only on physical. `search_vector` (simple FTS), `search_text` (trigram), `popularity` | select: everyone (incl. inactive). insert / update: own seller profile + `role = business`; no rating / review_count / app_store_product_id / seller_id change; no delete (soft delete = `is_active false`) |
| `public.cart_items` | PK `(user_id, product_id)`, quantity 1–99 | all four actions on own rows only; trigger rejects digital / inactive / over-stock / second currency (422) |
| `public.orders` | Buyer order, aggregate status, snapshot money, address jsonb, idempotency key, provider + reference. `buyer_id` SET NULL on account deletion | select: buyer, admin. No writes |
| `public.order_items` | Snapshotted lines (title, image, unit price, kind ≠ digital). `order_id` RESTRICT; product / seller SET NULL | select: buyer of the order, seller of the line, admin. No writes |
| `public.order_fulfillments` | `SellerOrder` slice per (order, seller): status, tracking, `refund_status` none/required/refunded, `refund_minor` | select: seller of the slice, buyer, admin. No writes |
| `public.entitlements` | One row per `original_transaction_id` (unique); renewals update it | select: own. No writes |
| `public.active_entitlements` (view, security_invoker) | Non-revoked, non-expired entitlements = `GET /me/entitlements` | own (through entitlements RLS) |
| `private.store_settings` | Singleton: `payment_provider` (`disabled` default, seed sets `mock`), `order_payment_timeout` (30 min) | none |
| `private.payment_events` | Webhook log, unique `(provider, event_id)` | none |
| `private.app_store_transactions` | Every verified StoreKit transaction, unique `transaction_id` | none |
| `private.app_store_notifications` | ASSN v2 log, unique `notification_uuid`, outcome | none |

Every FK is indexed; every public and private table has RLS enabled; every function has `search_path = ''`.

## RPCs and functions

Public, callable by clients (`security definer`, explicit `auth.uid()` / role checks):

| Signature | Grants | API |
|---|---|---|
| `store_config() → jsonb` | anon, authenticated | `GET /store/config` |
| `checkout(p_idempotency_key text, p_shipping_address jsonb default null) → jsonb {order, paymentProvider, paymentReference?}` | authenticated | `POST /me/orders` (the `checkout` function wraps it) |
| `my_order(p_order_id uuid) → jsonb Order` | authenticated | `GET /me/orders/:id` |
| `seller_orders(p_status text default null, p_limit int default 20, p_cursor text default null) → jsonb Page<SellerOrder>` | authenticated | `GET /me/seller/orders` |
| `seller_update_order(p_order_id uuid, p_status text, p_tracking_number text default null) → jsonb SellerOrder` | authenticated | `PATCH /me/seller/orders/:orderId` |
| `seller_stats() → jsonb` | authenticated | `GET /me/seller/stats` |

Computed fields (`security invoker`, RLS applies): `product_count(seller_profiles) → int`,
`is_owned(products) → bool`, `refund_pending_minor(orders) → bigint`. Use them in PostgREST selects,
e.g. `products?select=*,is_owned`.

Public, **service role only** (`security definer`, EXECUTE revoked from anon / authenticated):
`store_record_payment_reference(uuid, text) → jsonb`, `store_mark_order_paid(uuid) → text`,
`store_cancel_unpaid_order(uuid) → bool`,
`store_apply_payment_event(p_provider, p_event_id, p_type, p_outcome, p_order_id uuid, p_payment_reference, p_payload jsonb) → jsonb`,
`store_pending_refunds(p_limit int) → table`, `store_mark_slice_refunded(uuid) → bool`,
`store_grant_apple_entitlement(p_user_id uuid, p_transaction jsonb) → jsonb`,
`store_apply_app_store_notification(p_notification_uuid, p_type, p_subtype, p_transaction jsonb, p_payload jsonb) → jsonb`,
`store_expire_pending_orders() → int`.

Private (owner only unless noted): `checkout`, `checkout_result`, `lock_order`, `lock_slice`,
`restore_stock`, `aggregate_order_status`, `reaggregate_order`, `cancel_locked_unpaid`,
`mark_order_paid`, `cancel_unpaid_order`, `slice_shipping_share`, `cancel_locked_paid_slice`,
`update_slice`, `cancel_paid_slice`, `mark_slice_refunded`, `settle_inline_refund`,
`require_seller`, `order_json`, `order_item_json`, `seller_order_json`, `active_entitlements_json`,
`log_app_store_transaction`, `upsert_entitlement`, `expire_pending_orders`, `payment_provider`,
`normalize_address`, `iso`; triggers `validate_product`, `validate_cart_item`,
`normalize_seller_profile`, `guard_order_update`, `guard_order_item_update`,
`guard_fulfillment_update`, `store_before_profile_delete` (definer). Granted to API roles because
triggers call them as the caller: `raise_api` (anon / authenticated / service_role). `slice_transition_allowed` /
`order_transition_allowed` are service_role only since `20261120003000` (clients never write the order tables).

Plain table access (no RPC): browse (`products`, `seller_profiles`, home sections via filters +
`popularity` / `created_at` / `price_minor` sorts), cart CRUD, seller profile upsert
(`on_conflict=user_id`, omit `user_id`), seller product create / patch / soft delete, buyer order
list (`orders?select=*,order_items(*),refund_pending_minor`), entitlements list.

## Edge Functions

See `functions/README.md` for routes, inputs and secrets: `checkout`, `payment-webhook`,
`settle-refunds`, `apple-entitlements`, `app-store-notifications`.

## Where server behaviour moved

| Server | Supabase |
|---|---|
| `CreateProducts` CHECKs, `SellerController.normalizeAndValidate` | `products` CHECKs + `validate_product` trigger |
| `CartController.setQuantity` rules | `validate_cart_item` trigger |
| `CheckoutService.placeOrder` | `private.checkout` (same lock order; `update … where stock >= qty`) |
| `CheckoutService.withPayment` | `checkout` Edge Function + `store_record_payment_reference` |
| `OrderStateMachine` / `OrderTransitions` | transitions migration + guard triggers (enforced for every writer) |
| `OrdersController.confirmPayment` | `checkout` Edge Function, `/orders/:id/confirm-payment` |
| `PaymentWebhooksController` | `payment-webhook` + `store_apply_payment_event` |
| `PaymentProvider` / `Mock` / `Disabled` / `PaymentProviders.make` | `functions/_shared/payments/*`; active id in `private.store_settings` |
| `OrderRefunds.settle` | mock: inline in SQL (`settle_inline_refund`); real providers: `settle-refunds` |
| `PendingOrderExpiry` | `private.expire_pending_orders` + pg_cron |
| `AccountDeletion` (store part) | `store_before_profile_delete` trigger, fired by `auth.admin.deleteUser` in the `delete-account` function |
| `AppStoreTransactionVerifier` | `functions/_shared/apple.ts` |
| `EntitlementService` | `upsert_entitlement` / `store_grant_apple_entitlement` |
| (new) App Store Server Notifications v2 | `app-store-notifications` + `store_apply_app_store_notification` |
| `StoreSeed` | catalog: migration `20261120002000`; marketplace: `seeds/02_store.sql` (same ids, prices, images) |
| `users.user_type == Business` | `profiles.role = 'business'` via `private.current_user_role()` |

## Seed

Users from `01_core.sql`: traveler `a0000000-0000-4000-8000-000000000001`, business
`a0000000-0000-4000-8000-000000000002` (Wadi Musa Silver Workshop, `db43f9ba-…`). `02_store.sql` adds
`madaba@` / `deadsea@` / `wadirum@dalil.dev` as `…0003` / `…0004` / `…0005`. Result: 6 digital items
(the App Store catalog, byte-for-byte the server's ids, App Store ids and prices), 4 sellers, 16 listings
(9 physical, 7 experiences). Re-running never resets stock or `is_active`.

## Verification (local, plain Postgres 18 + `tests/_local_shim.sql`, DB `dalil_store_check`)

- All migrations (core + store) apply in order; both seeds apply and re-apply cleanly.
- `tests/store_rls_test.sql`: 111 assertions pass. `tests/core_rls_test.sql` still passes.
- Catalog checks: every public and private table has RLS, no unindexed FK, no function without `search_path`.
- Edge Functions: Deno is not installed, so they were only syntax-checked (Node type stripping). The
  mock provider HMAC and the error mapping were smoke-run under Node. Nothing else in them has run.

## Open risks

1. **Edge Functions are untested at runtime.** In particular `@peculiar/x509` + `jose` on the Supabase
   Edge runtime, and the Apple chain verification against a real StoreKit JWS. Test with a Sandbox
   purchase before launch. OCSP revocation of Apple certificates (which the server checks in production)
   is not ported.
2. ~~`config.toml` verify_jwt~~: closed, see "Gaps closed".
3. ~~Production catalog~~: closed, now migration `20261120002000_reference_data.sql`.
4. **Wire shape**: PostgREST returns snake_case rows. Only the RPCs and functions return API camelCase JSON.
   The iOS Supabase repositories need mappers. `SellerOrder.buyer` is `{ id, displayName, avatarPath, level }`
   (a storage path, not `avatarURL`). Opaque cursors exist only in `seller_orders`; other lists use
   PostgREST keyset filters.
5. **Image strings** are not validated as storage paths or URLs (the server's `MediaURLPolicy` limited
   them to `MEDIA_BASE_URL`). Sellers can store any string up to 2048 characters.
6. **Declined confirm-payment** follows API.md: the order is cancelled and stock restored. The server
   code only answered 402.
7. **Payment that succeeds after an order expired or was cancelled** is acknowledged with a `WARNING` log
   only (same as the server). The refund is manual.
8. **Expiry batch**: one pg_cron run cancels up to 100 orders in one transaction. The server used one
   transaction per order. It still uses `SKIP LOCKED`.
9. **Mock refunds settle inside the same transaction.** Real-provider refunds wait for `settle-refunds`,
   which must be scheduled.
10. Calling `public.checkout()` directly (not through the function) leaves an order without a payment
    until checkout is retried with the same key or the order expires. That is safe but surprising.
11. Account deletion removes everything under `<uid>/` in every bucket (`delete-account`). Product
    `image_urls` are free strings, so an image stored elsewhere (another user's folder, an external URL)
    is not removed.

## Manual steps for the owner

1. **Secrets**: `supabase secrets set APPLE_BUNDLE_ID=com.eightbitbiss.Dalil APPLE_APP_APPLE_ID=<numeric id> DALIL_ENV=production CRON_SECRET=<32+ random bytes>`.
   Set `PAYMENT_WEBHOOK_SECRET` only where `mock` runs (dev / staging). Never set `APPLE_ALLOW_XCODE_TRANSACTIONS` in production.
2. **Deploy**: `supabase functions deploy checkout apple-entitlements delete-account payment-webhook app-store-notifications settle-refunds`
   (`config.toml` sets `verify_jwt` per function).
3. **App Store Connect**: App Information → App Store Server Notifications → Version 2 URL for both
   Production and Sandbox: `https://<project-ref>.supabase.co/functions/v1/app-store-notifications`.
   An App Store Server API key (Issuer ID, Key ID, `.p8`) is **not** needed by this code, because it
   verifies JWS locally. It would only be needed to add transaction-history lookups later. Create the 6
   IAP products in App Store Connect with the ids in API.md §7.6.
4. **iOS**: set `appAccountToken` to the Supabase user id on every purchase. Otherwise notifications for
   purchases never posted by the app cannot be matched.
5. **pg_cron**: enable it (Dashboard → Integrations → Cron) and confirm the job exists with
   `select * from cron.job where jobname = 'dalil-expire-pending-orders';`. If the migration ran before
   pg_cron was enabled, schedule it by hand:
   `select cron.schedule('dalil-expire-pending-orders', '* * * * *', 'select private.expire_pending_orders(100)');`
6. **Real payment provider** (Tap / HyperPay / PayTabs): add the provider file, widen the
   `store_settings.payment_provider` check in a new migration, set its secrets, then
   `update private.store_settings set payment_provider = '<id>';`. Schedule `settle-refunds` with
   pg_cron + pg_net every few minutes, sending `X-Cron-Secret`. Until then production stays
   `disabled` (checkout shows "coming soon").
7. **Production catalog**: nothing to do; `supabase db push` applies migration `20261120002000`. After
   loading places content, run section 1 of `seeds/02_store.sql` (one `update`) to link the Petra AR
   tour to its place.

## Gaps closed (2026-11-20)

1. **`config.toml` functions.** All six functions are declared. `verify_jwt = true`: `checkout`,
   `apple-entitlements`, `delete-account`. `verify_jwt = false`: `payment-webhook`,
   `app-store-notifications` (signed payloads) and `settle-refunds`, which authenticates itself with the
   service role key or `X-Cron-Secret` (the cron path sends no JWT, and `sb_secret_` keys are not JWTs).
2. **Production catalog.** Migration `20261120002000_reference_data.sql` upserts the 6 digital products
   (values byte-for-byte the former seed section 1, `on conflict (app_store_product_id) do update`,
   never clearing an existing `place_id`). Section 1 of `seeds/02_store.sql` now only links
   `com.dalil.ar.petra.premium` to the `petra` place; seeds stay idempotent and re-runnable.
   `store_currencies` and `store_settings` were already in migration `20261120001000`.
3. **Account deletion.** New Edge Function `delete-account` (`POST`, user JWT → 204): removes every
   Storage object under `<uid>/` in every bucket (recursive, paginated, removed in chunks of 100), then
   `auth.admin.deleteUser(uid)`, then a best-effort second sweep. `deleteUser` deletes `auth.users`, the
   cascade deletes `public.profiles`, and the `BEFORE DELETE` trigger `profiles_store_before_delete`
   settles orders in the same transaction (the store test's section 10 deletes `auth.users` the same
   way GoTrue does). Migration `20261120002010` revokes `public.delete_my_account()` from `anon` /
   `authenticated`, since calling it directly leaked files.
4. **Tests.** `store_rls_test.sql` also checks the seed links the Petra AR tour to its place (112
   assertions). The migrations-only path (no seeds) was verified to contain exactly the 6 catalog
   products and 12 achievements.

Verification: DB `dalil_gaps_check`, shim + all migrations + both seeds run twice, then
`core_rls_test.sql` (OK) and `store_rls_test.sql` (all passed). `delete-account/index.ts` was
syntax-checked with Node type stripping only (no Deno); it has not run against Supabase.
