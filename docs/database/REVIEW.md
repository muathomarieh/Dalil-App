# Review of the Supabase migration

Review of branch `feature/supabase` at `5404d24` against `AIOS/Skills/sql-database-design.md` and current
Supabase guidance. Fixes are uncommitted. SQL fixes are four new forward-only migrations
(`20261120003000`–`20261120003030`). Existing migrations were edited only where a comment was false.

## Findings

| # | Severity | Where | Issue | Fix |
|---|---|---|---|---|
| 1 | **High** | `20261120001060` `private.checkout` | The buyer's profile was locked `FOR SHARE`, which does not block a concurrent `cart_items` insert. Each plpgsql statement takes a new snapshot, so a line added from a second device mid-checkout went into `order_items` without validation or stock reservation, and the order total no longer matched its lines. Reproduced with two sessions. | `20261120003000`: lock `FOR UPDATE`. The insert's FK check takes `FOR KEY SHARE` on the profile and now waits. `checkout_concurrency_check.sh` added. |
| 2 | **High** | `20261120001110` `store_before_profile_delete` | When a seller deleted their account, other buyers' `pendingPayment` orders with that seller's slice stayed payable. Paying them gave a paid slice with no seller, which could never ship, be cancelled (`cancel_locked_paid_slice` raises) or be refunded. The Vapor server had the same gap. | `20261120003000`: those orders are cancelled whole (stock restored). Test 11 in `store_rls_test.sql`; it fails without the fix. |
| 3 | **High** | `20261120001100` pg_cron guard | The guard reads `current_setting('shared_preload_libraries')`. Only superusers or `pg_read_all_settings` members may read it (checked locally), and the `postgres` migration role is not a superuser. `exception when others` swallowed the error, so on Supabase the job could silently never be created. Unpaid orders would then never expire and their stock would stay reserved. | `20261120003030`: on Supabase (`supabase_admin` exists) it runs `create extension if not exists pg_cron with schema pg_catalog` (the documented form) and `cron.schedule(...)`, with no error swallowing. On plain Postgres it only raises a notice. |
| 4 | Medium | `storage.objects` (`000600`, `002020`) | 11 policies meant 2–3 permissive policies per action for `authenticated`. Postgres ORs and evaluates all of them, which is what the advisor's "multiple permissive policies" warning flags. | `20261120003010`: one policy per action (`dalil buckets: …`), same rules. New tests cover listing, update, moving an object into another folder, and unknown buckets. |
| 5 | Medium | `products_city_idx (lower(city))` | The app filters with `city=ilike.<value>`. ILIKE cannot use a btree on `lower(city)`, so the index was never used. | `20261120003020`: replaced by GIN trigram `products_city_trgm_idx`, which serves ILIKE. |
| 6 | Low | `products_active_rating_idx`, `places_lat_lng_idx`, `products.search_text` + `products_search_trgm_idx` | Nothing queries them: the rating sort orders by `popularity`, there are no geo queries, and no RPC or filter reads products `search_text`. | `20261120003020`: dropped. |
| 7 | Low | `public.delete_my_account()` | Dead code. It was revoked from clients, and it needs `auth.uid()`, so `service_role` could not use it either. It was still an exposed `/rpc` endpoint. | `20261120003000`: dropped. Tests, docs and the function README updated. |
| 8 | Low | `private.slice_transition_allowed` / `order_transition_allowed` | `EXECUTE` was granted to `authenticated`, but only guard triggers on tables clients cannot write call them. | Revoked from `authenticated`. |
| 9 | Low | `private.order_json` | Repeated the `refund_pending_minor` query. | Now calls `public.refund_pending_minor(o)`. |
| 10 | Low | `000100` | `alter default privileges in schema private revoke execute … from public` does nothing: a per-schema default cannot revoke the global EXECUTE-to-PUBLIC. The comment claimed it did. | Comment corrected. The real protection is the explicit per-function revokes. New test: no function is executable by `PUBLIC`, and `anon` executes only an allowlist. |
| 11 | Low | Comments | Several comments were false: `000600` "product-images belongs to the Store migrations", `000400` "Edge Functions can use grant_achievement" (`private` is not exposed), `000700` "the Edge Function … calls this RPC", and the `001060` lock comment. | Corrected in place. |
| 12 | Low | Edge Functions | The UUID regex was copied in `checkout`, `delete-account` and `payments/mock.ts`. | `isUuid()` added to `_shared/http.ts` and used in all three. |
| 13 | Low | iOS `SupabaseOrderRepository.list` | Embedded `order_items` came back in no guaranteed order (a known open item). | Ordered like `my_order` (`order_items.order=created_at,title,id`). New test `orderListOrdersTheEmbeddedLinesLikeMyOrder`. |
| 14 | Low | iOS dead code / comments | `JSONCoding.makeEncoder()` was unused. `StorageMedia` said the product-images bucket did not exist. | Removed / corrected. |
| 15 | Docs | `docs/database/*` | `MIGRATIONS.md` said `product-images` was not in `config.toml` (it is). `TESTING.md` said no test touched `product-images` (`storage_test.sql` does). `MANUAL_STEPS.md` and `SQL_GUIDE.md` had stale pg_cron and lock text. | Fixed. All docs and NOTES updated for every change above. |

## Checked and fine

- RLS on every table in `public` and `private`. Every FK has a leading index. Every function sets
  `search_path = ''`. No `to public` policies. Every update policy has `with check`. Both views are
  `security_invoker`. Money is `bigint` minor units. All timestamps are `timestamptz`. Every FK declares
  `on delete`. Business invariants are check constraints.
- Every public function is meant to be an RPC or a PostgREST computed field. The service-role RPCs
  (`store_*`) are revoked from `anon` / `authenticated`.
- The `auth.users` trigger reads only `displayName` / `userType` from metadata and never grants `admin`.
- Webhook idempotency (`unique (provider, event_id)` + `on conflict do nothing` in the same transaction),
  the order state machine guard triggers, the lock order, and expiry `skip locked` are all correct.
- Edge Functions: one error shape (`serve` / `errorResponse`). `service_role` is used only server-side.
  JWT functions validate the token with `auth.getUser`. Webhooks verify signatures on the raw body.
  Inputs are validated.
- iOS: errors are mapped to `DataError` once (`withDataErrors`). `APIError.swift` is still needed
  (Edge Function bodies and `PT` codes). No Vapor-era DTOs or mappers are left unused.

## Deliberately not changed

- **`config.toml` `[storage.buckets.*]` duplicates the bucket migrations.** The CLI uses them for
  `supabase seed buckets`. The values match. Prod buckets come from the migrations.
- **`OrderDTO` (RPC camelCase) vs `OrderRowDTO` (table snake_case).** These are two wire shapes, chosen
  on purpose (see `supabase/functions/README.md`). Merging them would mean changing the API surface.
- **`private.update_slice` lists the seller's allowed moves itself** instead of calling
  `slice_transition_allowed`. The seller's set is a subset (no `pendingPayment` moves), and the guard
  trigger enforces the full machine anyway.
- **Trending feed computes `post_likes_in_window` for every matching post per page.** This is fine at
  current volume. A rollup table becomes worth it once the posts table is large.
- **Payment succeeded after the order expired:** this is logged as a `WARNING` only, and the refund is
  manual (now listed in README "Known gaps"). An automatic refund needs a new refund record for orders
  that were never paid, which is a product decision.
- **`profiles` keeps two select policies** (`to anon` and `to authenticated`). They target different
  roles, so this is not a multiple-permissive case.
- **Edge Functions were not run** (no Deno or Docker here). The TS edits are mechanical.

## Verification

- SQL, on `dalil_review_check`: shim, then all 26 migrations, then seeds twice, then `core_rls_test`
  OK, `store_rls_test` all assertions passed, `storage_test` OK, `checkout_concurrency_check.sh` OK.
- Catalog queries after the fixes: 0 tables without RLS, 0 unindexed FKs, 0 functions without
  `search_path`, 0 functions executable by `PUBLIC`, `anon` EXECUTE only on the allowlist, 0 duplicate
  permissive policies (`public` and `storage`), 0 prefix-redundant btree indexes, 0 update policies
  without `with check`.
- Negative check: without `20261120003000`, test 11 fails and the concurrency check reports the race.
- iOS: `xcodebuild … test -only-testing:DalilTests` on iPhone 17 Pro (iOS 26.5): 130 passed, 1 failed.
  The failure is the known `aiChatIgnoresBlankDrafts()` (AI chat delay), which is not related to these
  changes.
