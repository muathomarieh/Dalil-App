# Testing

Plain-SQL test files in `supabase/tests/`. pgTAP is not installed locally, so each check is a
small helper that **raises an exception on failure**. Everything runs inside one `begin; ... rollback;`,
so the database is unchanged afterwards and the tests can run again and again.

| File | Checks | Prints on success |
|---|---|---|
| `core_rls_test.sql` | 122 (profiles, settings, places, Arabic search, narration URLs, achievements / XP, posts, likes, search, feeds, storage, account deletion, structural checks) | `core_rls_test: OK` |
| `bug_reports_test.sql` | 14 (anon blocked, own insert trimmed, spoofed `user_id` / `status` refused, no update / delete, check constraints, 10-per-day limit, other users blind, admin sees all, removed with the account) | `bug_reports_test: OK` |
| `ai_chat_test.sql` | 43 (client grants, `match_knowledge_chunks` order / filters / languages, `ai_chat_start` / `ai_chat_finish`, daily cap and Amman day, owner RLS, cascades; needs pgvector) | `ai_chat_test: OK` |
| `gamification_test.sql` | 68 (Photo Challenge: anon / no session refused, +50 XP once per place, repeat = already completed, unknown place PT404, no direct writes, third place → `photo-challenge-all` + `level-5`; reviews: anon blind, author default, trim, unique, rating / length checks, no spoofed `user_id` or moved `place_id`, others cannot edit / delete, admins delete any, aggregates on insert / update / delete / account deletion, hand-written ratings overwritten, `first-review` / `review-all-places`; `first-question` via `ai_chat_start`; `first-ar` via `record_ar_view` (anon refused, once, unknown experience PT404); cascades) | `gamification_test: OK` |
| `store_rls_test.sql` | 112 (catalog constraints, anon, cart, sellers, checkout, state machine, payments, webhooks, expiry, entitlements, App Store notifications, account deletion) | `store_rls_test: all assertions passed` (plus one `NOTICE: ok …` per check) |

Last verified on 2026-12-28 against Homebrew Postgres 18 (pgvector) with the shim, all migrations and
both seeds: all eight files pass.

## How to run

The tests expect the shim (or a real Supabase database), all migrations and **both seeds** (they use the
demo users, the 9 places and the `mock` provider the store seed sets).

```bash
DB=dalil_check
dropdb --if-exists $DB && createdb $DB
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/_local_shim.sql
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -d $DB -f "$f" || break; done
for f in supabase/seeds/*.sql;      do psql -v ON_ERROR_STOP=1 -d $DB -f "$f" || break; done
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/core_rls_test.sql
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/store_rls_test.sql
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/storage_test.sql
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/bug_reports_test.sql
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/ai_chat_test.sql   # needs pgvector (brew install pgvector)
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/gamification_test.sql   # also needs pgvector (ai_chat_start)
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/ai_voice_test.sql
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/ai_transcribe_test.sql
zsh supabase/tests/checkout_concurrency_check.sh $DB
```

`ON_ERROR_STOP=1` makes `psql` stop at the first failing check and exit non-zero, so the command is
usable in a script or CI. A failure looks like `ERROR: FAIL [cannot change own role]: expected SQLSTATE 42501 ...`.

On the Supabase CLI stack, point `psql` at `postgresql://postgres:postgres@127.0.0.1:54322/postgres`
instead (skip the shim). This has not been tried yet.

## The shim

`_local_shim.sql` fakes just enough of Supabase for the migrations to apply on plain Postgres:

- roles `anon`, `authenticated` (`nologin noinherit`), `service_role` (`bypassrls`), `supabase_auth_admin`;
- schemas `auth`, `storage`, `extensions` with `pgcrypto` and `pg_trgm`;
- a minimal `auth.users` table and `auth.jwt()`, `auth.uid()`, `auth.role()`, which read the
  `request.jwt.claims` setting exactly like Supabase does;
- `storage.buckets`, `storage.objects` (RLS on) and `storage.foldername()`;
- Supabase's default privileges on `public` (everything granted to the three API roles), so the
  migrations' `revoke all` lines are tested against the same starting point as production.

Never run it against a Supabase project: it would create conflicting objects.

## Impersonating a user

PostgREST does two things per request: it puts the JWT claims into the setting `request.jwt.claims` and
switches to the role named in the token. The tests do the same by hand:

```sql
begin;
select set_config('request.jwt.claims',
                  '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select * from public.user_settings;    -- now runs with RLS as the demo traveler

reset role;
rollback;
```

- `set_config(..., true)` and `set local` only last until the end of the transaction.
- `auth.uid()` returns the `sub` claim, so every policy sees that user.
- Use `'{"role":"anon"}'` + `set local role anon` for a signed-out caller.
- `reset role` goes back to the superuser that owns everything, used for fixtures and for calling
  service-role functions (the superuser can execute them; the store test calls `store_mark_order_paid`
  that way).

The store test wraps the claim in a helper: `pg_temp.login('<uuid>')`.

## The helpers

```sql
pg_temp.check(ok boolean, label)                 -- raises unless ok is true
pg_temp.expect_error(stmt, expected_sqlstate, label)  -- runs stmt, raises unless it fails with that SQLSTATE
pg_temp.expect_rows(stmt, expected_count, label)      -- runs stmt, checks rows affected (RLS denial = 0 rows)
```

(The store file uses the same three with the label first.) They live in `pg_temp`, so they disappear
with the session. `expect_rows(..., 0)` is how RLS denials of update / delete are tested: they do not
error, they just touch nothing.

## What is covered

core_rls_test.sql:

- Sign-up trigger: profile from `full_name`, `userType=admin` ignored, settings row created.
- anon: reads places, AR, achievements, feed, UserSummary columns; cannot read `bio`, settings, likes,
  earned achievements; cannot post, like, update places, award XP; bad sort /
  category / cursor → `22023`; search by prefix, category, and no-letter input; Arabic search on the
  seeded `name_ar` / `description_ar` (prefix, infix, both castles, diacritics in content ignored).
- Owner: XP 200 → level 2 / next 300; profile edits trimmed and validated; cannot change `role`,
  `user_type`, XP, stats or read `role`; cannot self-grant achievements; settings own-only.
- Posts: normalisation (trim, hashtag dedupe, author default), feed join, search AND semantics, all
  limits (text, images, hashtags, own image paths, category), `likes_count` and `image_paths` not writable.
- Likes: idempotent like / unlike, counter, `liked_by_me` per caller, unknown post `P0002`, cannot like
  for others; trending order and both keyset second pages.
- Non-owner: cannot edit / delete others' profile, posts, settings, likes, files.
- `set_user_type`: once only, role follows, `admin` refused. Admin writes places; lat range; Arabic infix
  and phrase search; narration URLs must be absolute; admin uploads to `place-audio`.
- XP: `grant_achievement` idempotent, credited once.
- Storage: own folder only for upload / list / update; travelers cannot upload to `place-images` or `place-audio`; cannot move an object into another user's folder;
  no policy for unknown buckets.
- Account deletion: the old `delete_my_account` RPC is gone; deleting `auth.users` cascades profile,
  posts, likes and decrements counters.
- Structure: RLS on every public table, every public FK has an index, every function sets `search_path`,
  no function executable by `PUBLIC`, `anon` executes only an allowlist, transition helpers not
  client-executable, one permissive policy per (table, role, command) in `public` and `storage`, no
  btree index that is a prefix of another, the review index changes applied.

store_rls_test.sql:

1. Catalog constraints for any writer; the 6 canonical digital products; the Petra link.
2. anon: browse, `store_config`, no cart / orders / checkout.
3. Cart: upsert, stock limit, own rows only, no price / stock edits, traveler cannot open a store.
4. Sellers: create, normalise, no digital / Dalil-only categories, own storefront only, Dalil-owned
   columns not writable, soft delete only.
5. Checkout: address rules, totals with shipping, idempotent replay, stock to 0, cart cleared,
   snapshots, `my_order`, clients cannot write orders; a second buyer gets "sold out" and nothing
   changes; the guarded `update ... where stock >= qty` never overdraws; `disabled` → PT503.
6. State machine: seller cannot touch an unpaid slice, other sellers get 404, travelers get PT403;
   mark paid (idempotent); ship with tracking; illegal moves PT409; seller stats; aggregate `delivered`;
   guard triggers stop even the service role; two-seller order, cancel one slice, stock restored only
   for it, refund = subtotal + shipping share, mock refund settled, order stays paid.
7. Payment webhooks exactly once.
8. Unpaid-order expiry.
9. StoreKit entitlements idempotent per `originalTransactionId`; App Store `REFUND` revokes; redelivery no-op.
10. Account deletion: pending order cancelled, stock restored, order kept with `buyer_id` null and the
    address redacted.
11. Seller deletion cancels another buyer's unpaid order that contains its slice (the order can no
    longer be paid).

storage_test.sql: `product-images` upload in the business user's own folder only; travelers cannot
upload there; travelers cannot list a seller's objects.

ai_chat_test.sql (needs pgvector):

- Grants: clients cannot read `knowledge_chunks`, call `match_knowledge_chunks` / `ai_chat_start` /
  `ai_chat_finish`, or write `ai_usage`.
- `match_knowledge_chunks`: nearest first, place filter keeps general chunks, preferred language first.
- `ai_chat_start` / `ai_chat_finish`: message validation, conversation created and continued, history
  returned, empty reply not stored, usage counted on the Asia/Amman day, other
  users' conversations refused (PT404), daily cap PT429 without counting the refused request.
- RLS: owners read their chats and usage, cannot edit messages or reset usage, can delete conversations
  (messages cascade); other users see nothing.
- Cascades: chat history goes with the account, chunks go with their place; `match_count` clamped to 20.

checkout_concurrency_check.sh (two sessions, `zsh supabase/tests/checkout_concurrency_check.sh <db>`): an
open `private.checkout` blocks a concurrent `cart_items` insert for the same buyer (the second session hits
its `lock_timeout`). See [REVIEW.md](REVIEW.md).

## What is not covered

- Edge Functions against a real Supabase stack (only syntax-checked; `ai-chat` also has Deno unit tests: `deno test supabase/functions/ai-chat/`). Test them on a staging project
  ([MANUAL_STEPS.md](MANUAL_STEPS.md)).
- Real Supabase Auth (passwords, Apple / Google tokens) and the real Storage API.
- pg_cron scheduling (not installed locally).
- PostgREST's HTTP mapping of the SQLSTATEs (verified by reading PostgREST's documented behaviour only).
