# Dalil Edge Functions

Deno / TypeScript. Shared code lives in `_shared/`. Errors use the API.md §0 shape `{ error: true, code, reason }`.
Store SQL raises `PT<status>` with `hint` = API code, and `_shared/http.ts` maps it.

| Function | Route | JWT | Purpose |
|---|---|---|---|
| `checkout` | `POST /checkout` `{ shippingAddress?, idempotencyKey }` → 201 `{ order, payment }` | user | Runs `public.checkout()` (atomic), then creates the provider payment and stores its reference |
| `checkout` | `POST /checkout/orders/:id/confirm-payment` `{ providerReference? }` → `Order` | user | `mock` marks the order paid (`"fail"` = decline → order cancelled, 402) |
| `payment-webhook` | `POST /payment-webhook/:provider` → `{ received, duplicate }` | **none** (`verify_jwt = false`) | Provider signature on the raw body, then `store_apply_payment_event` (exactly once) |
| `settle-refunds` | `POST /settle-refunds` → summary | service role key or `X-Cron-Secret` | Refunds `required` slices through a real provider (mock refunds settle in SQL) |
| `apple-entitlements` | `POST /apple-entitlements` `{ signedTransaction }` → `[Entitlement]` | user | Verifies the StoreKit 2 JWS and grants via `store_grant_apple_entitlement` |
| `app-store-notifications` | `POST /app-store-notifications` `{ signedPayload }` | **none** (`verify_jwt = false`) | App Store Server Notifications v2: refunds / revocations / renewals |
| `delete-account` | `POST /delete-account` (no body) → 204 | user | `DELETE /me`: removes every Storage object under `<uid>/` in every bucket (recursive, paginated), then `auth.admin.deleteUser(uid)` (cascades + the Store `BEFORE DELETE` trigger on `profiles`), then a best-effort second Storage sweep |

`supabase/config.toml` declares every function: `verify_jwt = true` for `checkout`, `apple-entitlements`
and `delete-account`; `verify_jwt = false` for `payment-webhook`, `app-store-notifications` (signed
payloads) and `settle-refunds` (it checks the service role key or `X-Cron-Secret` itself; the cron
header path carries no JWT).

### delete-account

- `public.delete_my_account()` is no longer executable by `anon` / `authenticated` (migration
  `20261120002010`): called directly it would delete the account but leave the user's files public.
  Clients must call this function instead.
- Order of work: Storage first, so a Storage failure (500 `internal`) leaves the account intact and
  the call can be retried. If `deleteUser` fails (for example the Store trigger raises), the files are
  already gone but the account and its data stay; the error is logged.
- The access token stays valid until it expires (15 min), so the function sweeps Storage again after
  the deletion. The app should sign out locally right after the 204.
- Responses are bodiless 204 on success; errors use `{ error: true, code, reason }` (401 without a
  valid session).

## Secrets

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected by Supabase.

| Secret | Used by | Value |
|---|---|---|
| `PAYMENT_WEBHOOK_SECRET` | `checkout`, `payment-webhook`, `settle-refunds` (when provider is `mock`) | ≥ 32 random bytes. The mock webhook signature is `X-Mock-Signature: hex(HMAC-SHA256(secret, raw body))` |
| `APPLE_BUNDLE_ID` | `apple-entitlements`, `app-store-notifications` | `com.eightbitbiss.Dalil` (the app's `PRODUCT_BUNDLE_IDENTIFIER`) |
| `APPLE_APP_APPLE_ID` | same | Numeric App Store app id. Without it only Sandbox transactions are accepted |
| `APPLE_ALLOW_XCODE_TRANSACTIONS` | same | `true` only for local development (unsigned Xcode `.storekit` transactions) |
| `DALIL_ENV` | all | `production` in production: refuses the `mock` provider and Xcode transactions |
| `CRON_SECRET` | `settle-refunds` | ≥ 32 random bytes, sent as `X-Cron-Secret` by the scheduler |

```bash
supabase secrets set APPLE_BUNDLE_ID=com.eightbitbiss.Dalil APPLE_APP_APPLE_ID=<id> DALIL_ENV=production CRON_SECRET=<random>
# config.toml carries verify_jwt per function, so a plain deploy is enough:
supabase functions deploy checkout apple-entitlements delete-account payment-webhook app-store-notifications settle-refunds
```

## Payment providers

The active provider is `private.store_settings.payment_provider` (read through `store_config()`), so SQL
and functions always agree. `disabled` is the production default (checkout 503, webhooks 404);
the local seed sets `mock`. A real provider is one file in `_shared/payments/` implementing
`PaymentProvider`, one line in `registry.ts`, and a migration widening the `payment_provider` check.

## Wire shape

Plain PostgREST reads return snake_case columns; the store RPCs and these functions return API
camelCase JSON. That is deliberate and not changing: the iOS repositories map snake_case rows to
their DTOs.

## Local run

`supabase start && supabase functions serve` (needs Docker and the Supabase CLI). The functions were
syntax-checked only; see `supabase/NOTES_STORE.md` for open risks.
