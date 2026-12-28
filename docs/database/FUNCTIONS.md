# Functions, triggers and Edge Functions

Every SQL function in `public` and `private`, then every Edge Function in `supabase/functions/`.

Rules every SQL function follows (checked by `core_rls_test.sql`):

- `set search_path = ''` and fully qualified names (`public.orders`, `pg_catalog.btrim`). A definer
  function with a mutable search path can be tricked into calling an attacker's object; an empty path
  rules that out.
- `security invoker` (runs with the caller's rights, RLS applies) unless it must do something the
  caller may not; then `security definer` with its own `auth.uid()` / role checks.
- `execute` revoked from `PUBLIC`, then granted explicitly.

How to call them: public functions are `POST /rest/v1/rpc/<name>` with a JSON body of named arguments
(`{"p_post_id": "..."}`), or `client.rpc("name", params:)` in supabase-swift. Private functions are not
reachable over HTTP.

## Error codes

| SQLSTATE | Raised by | HTTP (PostgREST) | API code |
|---|---|---|---|
| `22023` invalid_parameter_value | core RPCs: unknown category / sort, bad cursor | 400 | `bad_request` |
| `P0002` no_data_found | `like_post` / `unlike_post`: unknown post | 404 | `not_found` |
| `42501` insufficient_privilege | missing grant, RLS `with check` failure, "Sign in required." | 401 (anon) / 403 | `unauthorized` / `forbidden` |
| `23514` check_violation | check constraints, `normalize_post`, `set_user_type` | 400 | client maps to `validation_failed` (422) |
| `23503` foreign_key_violation | e.g. unknown `place_id` on a post | 409 | client maps to `validation_failed` |
| `PT400`…`PT503` | Store functions via `private.raise_api(code, reason)` | the number after `PT` | `hint` = the API code |

`private.raise_api` mapping: `bad_request` PT400, `unauthorized` PT401, `payment_failed` PT402,
`forbidden` PT403, `not_found` PT404, `conflict` PT409, `validation_failed` PT422, `unavailable` PT503,
anything else PT500 with hint `internal`. The PostgREST error body is `{ code: "PT422", message: <reason>,
hint: "validation_failed" }`; Edge Functions turn it into `{ error: true, code, reason }`.

---

## Core helpers (private)

| Function | Security | Execute | Purpose |
|---|---|---|---|
| `set_updated_at() returns trigger` | invoker | triggers only | `new.updated_at := now()` before every update |
| `array_text(text[]) returns text` | invoker, immutable | anon, authenticated, service_role | `array_to_string` is only STABLE, generated columns need IMMUTABLE |
| `search_terms(text) returns text[]` | invoker, immutable | same | lower-cases, splits on whitespace + ASCII/Arabic punctuation, max 8 terms |
| `prefix_tsquery(text) returns tsquery` | invoker, immutable | same | `pet ros` → `'pet':* & 'ros':*` (`simple`); null when nothing searchable |
| `search_phrase(text) returns text` | invoker, immutable | same | terms joined by one space, for the trigram `like '%…%'` |
| `current_user_role() returns text` | **definer**, stable | anon, authenticated, service_role | `select role from profiles where id = auth.uid()` |
| `is_admin() returns boolean` | **definer**, stable | same | `coalesce(current_user_role() = 'admin', false)` |

Why `current_user_role` is a definer: `authenticated` has no select grant on `profiles.role`, and a
policy on `profiles` that queried `profiles` would recurse. As definer it reads the column directly.

```sql
create or replace function private.current_user_role()
returns text language sql stable security definer set search_path = ''
as $$ select p.role from public.profiles p where p.id = (select auth.uid()) $$;
```

## Profiles (private triggers)

| Function | Security | Fires | What it does |
|---|---|---|---|
| `handle_new_user()` | **definer** | `on_auth_user_created` after insert on `auth.users` | creates `profiles` + `user_settings` from safe metadata (see [AUTH_AND_RLS.md](AUTH_AND_RLS.md#sign-up-authusers--profiles)); `on conflict do nothing` on both |
| `normalize_profile()` | invoker | `profiles_normalize` before insert / update of `display_name, avatar_path` | trims `display_name`; blank `avatar_path` → null |

`handle_new_user` must be a definer: it runs as the Auth service's role, which has no rights on `public.profiles`.

## Achievements and XP (private)

| Function | Security | Execute | What it does |
|---|---|---|---|
| `award_xp(p_user_id uuid, p_amount integer) returns integer` | **definer** | service_role | atomic `current_xp = greatest(0, current_xp + p_amount)`, returns the new XP |
| `user_achievements_snapshot_xp()` trigger | **definer** | before insert on `user_achievements` | copies `achievements.xp_reward` into `new.xp_awarded` |
| `user_achievements_apply_xp()` trigger | **definer** | after insert / delete | insert: `award_xp(+xp_awarded)`; delete: `award_xp(-xp_awarded)` |
| `grant_achievement(p_user_id uuid, p_achievement_id uuid) returns boolean` | **definer** | service_role | idempotent grant: true when newly granted (XP credited once) |

```sql
create or replace function private.award_xp(p_user_id uuid, p_amount integer)
returns integer language sql security definer set search_path = ''
as $$
  update public.profiles
     set current_xp = greatest(0, current_xp + p_amount)
   where id = p_user_id
  returning current_xp
$$;
```

Snapshotting `xp_awarded` means a later change to `xp_reward`, or a revoke, always debits exactly what was
credited. `level` and `next_level_xp` are generated columns, so they follow automatically.

Note: `private` is not exposed over HTTP, so `grant_achievement` is callable from SQL (SQL editor,
`psql`, a future public wrapper) but not from supabase-js.

### Automatic grants (20261204000100–000300)

`private.grant_achievement_by_slug(p_user_id uuid, p_slug text) returns boolean` (definer, service_role
only): looks the slug up and calls `grant_achievement`; false when already earned or the slug is not in the
catalog. Every automatic grant goes through it, so XP always flows `user_achievements` → `award_xp`.

| Achievement (slug, XP) | Granted by |
|---|---|
| `photo-challenge-petra` / `-qusayr-amra` / `-qasr-kharana` (common, 50) | `photo_challenge_completions_grant_achievements` (after insert). This **is** the Photo Challenge reward |
| `photo-challenge-all` (rare, 150) | same trigger, when the user has completed all three places |
| `first-review` (common, 50) | `place_reviews_grant_achievements` (after insert) |
| `review-all-places` (rare, 150) | same trigger, when the user has reviewed all three places |
| `first-question` (common, 50) | `ai_messages_grant_first_question` (after insert on `ai_messages` when `role = 'user'`, i.e. `ai_chat_start`); backfilled for existing chats |
| `level-5` (epic, 100) | `profiles_grant_level_achievements` (after update of `current_xp` when `level` goes from < 5 to ≥ 5; the grant's own XP update cannot re-fire it); backfilled |
| `first-ar` (common, 50) | `public.record_ar_view(p_experience_id)` (20261204001100), called by the app when an AR experience's model has loaded; client-asserted like the Photo Challenge, once per user |

"All three places" means the slugs `petra`, `qusayr-amra`, `qasr-kharana` (hard-coded in the triggers); the
places added later do not count.
Grants are never revoked when the review / completion is deleted. The old attraction achievements
(`petra`, `desert-castles`, `jerash`, …) still have no automatic grant.

## Photo Challenge and reviews

### complete_photo_challenge(p_place_id uuid) returns jsonb

Definer, `authenticated` only. Inserts `(auth.uid(), p_place_id)` into `photo_challenge_completions`
`on conflict do nothing`; the insert trigger grants the achievements. Returns
`{ alreadyCompleted, xpAwarded, completedAt, achievements: [{ id, slug, title, description, imageUrl, rarity, xpReward }] }`:
`xpAwarded` is the challenge's own XP (50, or 0 on a repeat); `achievements` lists the *other* achievements
this call unlocked (`photo-challenge-all`, `level-5`), found by diffing the user's `user_achievements`
before and after. Errors: `PT401 unauthorized` (no session), `PT404 not_found` (unknown place).

Trust trade-off: recognition runs on the device (Core ML), so the server cannot verify the photo and the
client asserts success. The RPC therefore does the minimum: own user only, existing place only, once per
place. A modified client can at most claim the three challenges (3 × 50 + 150 XP per account).

### Derived place ratings

- `private.places_derive_rating()` — before insert / update of `rating`, `review_count` on `places`:
  `rating = round(avg(place_reviews.rating), 2)` (0 without reviews), `review_count = count(*)`.
- `private.place_reviews_sync_place()` — after insert / update of `rating`, `place_id` / delete on
  `place_reviews`: `update places set rating = rating` for the affected place(s), which fires the trigger
  above. Recounting (instead of +1/−1) stays exact under concurrency: writers serialise on the `places` row
  and each recount runs with a fresh snapshot. Side effect: `places.updated_at` moves on every review change.
- `private.normalize_place_review()` — trims `text`.

## Posts (private)

| Function | Security | Execute | What it does |
|---|---|---|---|
| `normalize_post()` trigger | invoker | `posts_normalize` before insert / update of `title, text, hashtags, location, image_paths, author_id` | trims; blank title / location → null; hashtags: trim, strip leading `#`, drop empties, case-insensitive dedupe keeping the first spelling; raises `23514` for a tag > 50 chars or an image path outside `<author_id>/` |
| `post_likes_maintain_count()` trigger | **definer** | `post_likes_count` after insert / delete on `post_likes` | `likes_count + 1` / `greatest(likes_count - 1, 0)`. Definer because the liker has no update grant on `likes_count` |
| `post_likes_in_window(p_post_id uuid, p_from timestamptz, p_to timestamptz) returns integer` | **definer**, stable | anon, authenticated, service_role | count of likes in `(p_from, p_to]`. Definer so the trending sort can count likes the caller cannot see, without revealing who liked |

The hashtag dedupe, as written:

```sql
select coalesce(pg_catalog.array_agg(t order by ord), '{}')
  into new.hashtags
  from (
    select distinct on (pg_catalog.lower(t)) t, ord
    from (
      select pg_catalog.btrim(pg_catalog.regexp_replace(pg_catalog.btrim(x), '^#+', '')) as t, ord
      from pg_catalog.unnest(coalesce(new.hashtags, '{}')) with ordinality as u(x, ord)
    ) cleaned
    where t is not null and t <> ''
    order by pg_catalog.lower(t), ord
  ) deduped;
```

## Core public RPCs

### search_places

```sql
public.search_places(
  p_q text default null, p_category text default null, p_limit integer default 20,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null
) returns setof public.places
```

Invoker, stable. Execute: anon, authenticated, service_role. `GET /places?category&q&limit&cursor`.
Limit clamped to 1–50. Keyset: pass the last row's `created_at` and `id`. Errors: `22023` unknown
category, or only one of the two cursor values.

```sql
select pl.*
from public.places pl
where (nullif(p_category, '') is null or pl.category = p_category)
  and (tsq is null or pl.search_vector @@ tsq or pl.search_text like '%' || phrase || '%')
  and (p_cursor_id is null or (pl.created_at, pl.id) < (p_cursor_created_at, p_cursor_id))
order by pl.created_at desc, pl.id desc
limit lim;
```

### list_posts

```sql
public.list_posts(
  p_category text default null, p_place_id uuid default null, p_author_id uuid default null,
  p_q text default null, p_sort text default 'newest', p_limit integer default 20,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_cursor_score integer default null, p_window_end timestamptz default null
) returns table (id, author_id, author_display_name, author_avatar_path, author_level, title, text,
                 hashtags, category, place_id, place_name, location, image_paths, likes_count,
                 liked_by_me, created_at, updated_at, trending_score, window_end)
```

Invoker, stable. Execute: anon, authenticated, service_role. `GET /posts`.

- `p_sort = 'newest'`: keyset on `(created_at, id)`; `trending_score` and `window_end` are null.
- `p_sort = 'trending'`: score = likes in `(window_end - 7 days, window_end]`, order
  `score desc, created_at desc, id desc`. First page: omit `p_window_end` (uses `now()`). Next pages: pass
  back `window_end`, `trending_score`, `created_at`, `id` of the last row, so the window stays frozen
  while the user scrolls.

Errors (`22023`): sort not `newest` / `trending`; unknown category; half a cursor; a trending cursor
(score or window) with `newest`; a trending cursor missing score or window.

### like_post / unlike_post

```sql
public.like_post(p_post_id uuid)   returns table (likes_count integer, liked_by_me boolean)
public.unlike_post(p_post_id uuid) returns table (likes_count integer, liked_by_me boolean)
```

Invoker, volatile. Execute: authenticated, service_role. `PUT` / `DELETE /posts/:id/like`. Both idempotent:

```sql
insert into public.post_likes (post_id)            -- user_id defaults to auth.uid()
select p.id from public.posts p where p.id = p_post_id
on conflict do nothing;
return query select p.likes_count, true from public.posts p where p.id = p_post_id;
```

Errors: `42501` "Sign in required." (no `auth.uid()`), `P0002` "Post not found.".

### set_user_type

`public.set_user_type(p_user_type text) returns text`. **Definer**, volatile. Execute: authenticated,
service_role. Sets the type once while `user_type_chosen_at is null` and returns the current type.
Definer because clients have no update grant on `user_type` / `role`. Errors: `42501` not signed in,
`23514` value not Traveler / Business. SQL in [AUTH_AND_RLS.md](AUTH_AND_RLS.md#apple--google-first-sign-in-set_user_type).

### delete_my_account (dropped)

`public.delete_my_account()` existed until migration `20261120003000`, which dropped it: it could not
remove Storage files, was revoked from clients in `20261120002010`, and needed `auth.uid()`, so the
service role could not use it either. Account deletion is the `delete-account` Edge Function.

---

## Store helpers (private)

| Function | Security | Execute | Purpose |
|---|---|---|---|
| `raise_api(p_code text, p_reason text) returns void` | invoker | anon, authenticated, service_role | raises `PTnnn` + hint (table above). Granted because invoker triggers call it as the client |
| `iso(timestamptz) returns text` | invoker, stable | owner | `YYYY-MM-DDTHH:MM:SSZ` in UTC, the API date format |
| `payment_provider() returns text` | invoker, stable | owner | `store_settings.payment_provider` |
| `normalize_address(jsonb) returns jsonb` | invoker, stable | owner | trims, validates lengths, upper-cases an ISO alpha-2 `country`, drops empty optionals; PT422 on any violation; null in → null out |
| `slice_transition_allowed(from, to) returns boolean` | invoker, immutable | service_role (owner) | allowed slice moves (see [STORE_FLOWS.md](STORE_FLOWS.md#order-state-machine)) |
| `order_transition_allowed(from, to) returns boolean` | invoker, immutable | service_role (owner) | allowed aggregate order moves |
| `order_item_json(order_items) returns jsonb` | invoker, stable | owner | API `OrderItem` |
| `order_json(uuid) returns jsonb` | invoker, stable | owner | API `Order` (items, totals, address, `refundPendingMinor` via `public.refund_pending_minor(o)`, ISO dates) |
| `seller_order_json(uuid) returns jsonb` | invoker, stable | owner | API `SellerOrder` for one slice; `buyer` omitted once the buyer deleted their account |
| `require_seller() returns uuid` | invoker, stable | owner | caller's seller profile id; PT401 not signed in, PT403 not `business`, PT404 no seller profile |

"Owner" = no grant to API roles; reachable only from definer functions.

## Store triggers (private)

| Function | Fires | What it enforces |
|---|---|---|
| `normalize_seller_profile()` | before insert / update of `store_name, bio, city, logo_url, cover_url` | trims; blank images → null; PT422 empty `store_name` / `city` |
| `validate_product()` | before insert / update of the business columns | trims, upper-cases currency, blank city → null; PT422 for: seller + digital, seller + Dalil-only category, seller + App Store id, empty title, unknown currency, stock on non-physical, stock out of range, > 8 images, bad image string, unknown `place_id` |
| `validate_cart_item()` | before insert / update of `product_id, quantity` | PT404 unknown product; PT422 digital, inactive, quantity > stock (`sold out` / `Only N left`), second currency in the cart |
| `guard_order_update()` | before update on `orders` | PT409 if money, currency, keys, provider or `created_at` change; if `buyer_id` changes to anything but null; if `payment_reference` changes once set; if the status move is not allowed. Sets `paid_at` on pendingPayment → paid |
| `guard_order_item_update()` | before update on `order_items` | PT409 on any change except `product_id` / `seller_id` becoming null (FK `set null`) |
| `guard_fulfillment_update()` | before update on `order_fulfillments` | PT409 on amount / ownership change, illegal status move, illegal refund move (`none → required` only together with `paid → cancelled`; `required → refunded`), or a `refund_minor` change outside `none → required` |
| `store_before_profile_delete()` (**definer**) | before delete on `profiles` | settles Store data on account deletion (below) |

All are invoker except the last, so they also bind the service role and the SQL editor: the state
machine cannot be bypassed by any writer.

## Order transitions (private, owner only)

Lock order everywhere is **order → fulfillment → products (by id)**, the same as checkout, which rules
out deadlocks between checkout, payment, seller updates and expiry.

| Function | What it does |
|---|---|
| `lock_order(uuid) returns orders` | `select ... for update`; PT404 when missing |
| `lock_slice(order_id, seller_id) returns order_fulfillments` | locks one seller's slice; PT404 |
| `restore_stock(order_id, seller_id)` | locks the limited-stock products in id order, then adds the line quantities back (one seller's lines, or all when `seller_id` is null) |
| `aggregate_order_status(order_id, current) returns text` | `pendingPayment` / `refunded` stay; no live slices → `refunded` if all refunded else `cancelled`; all live delivered → `delivered`; all live shipped or delivered → `shipped`; else `paid` |
| `reaggregate_order(order_id) returns text` | writes the aggregate when it changed |
| `cancel_locked_unpaid(order_id)` | restore all stock, pending slices → cancelled, order → cancelled |
| `mark_order_paid(order_id) returns text` | `markedPaid` (order + slices → paid, `paid_at`), `alreadyPaid` (paid / shipped / delivered), PT409 otherwise |
| `cancel_unpaid_order(order_id) returns boolean` | cancels if `pendingPayment`, else false |
| `slice_shipping_share(order_fulfillments) returns bigint` | the flat fee this slice paid: currency fee if the slice has a physical line, capped by `orders.shipping_minor`; 0 otherwise |
| `cancel_locked_paid_slice(order_fulfillments)` | PT409 if the seller is gone; restore the slice's stock; status cancelled, `refund_status = 'required'`, `refund_minor = subtotal + shipping share` |
| `update_slice(order_id, seller_id, target, tracking) returns uuid` | seller move: same status = idempotent (may set tracking for shipped / delivered); allowed moves `paid→shipped`, `paid→delivered`, `paid→cancelled`, `shipped→delivered` else PT409; PT422 tracking > 100; then re-aggregates |
| `cancel_paid_slice(order_id, seller_id) returns uuid` | account-deletion variant: cancels only a `paid` slice, null otherwise |
| `mark_slice_refunded(slice_id) returns boolean` | `required → refunded`, re-aggregates (order may become `refunded`) |
| `settle_inline_refund(slice_id) returns boolean` | if the active provider is `mock` and the order was paid with `mock`, marks the refund done now; else leaves it `required` |

## Checkout

### private.checkout(p_buyer_id uuid, p_idempotency_key text, p_shipping_address jsonb) returns uuid

Owner only. One transaction:

1. PT503 if the provider is `disabled`; PT422 for a key outside 1–100 chars; normalise the address.
2. Replay: an order with the same `(buyer, key)` is returned as is.
3. Lock the buyer's profile `for update` (PT401 if gone), lock the cart rows, re-check the key (a
   concurrent request may have committed). `for update` (since `20261120003000`; it was `for share`)
   blocks a concurrent cart insert: its foreign-key check takes `for key share` on the profile. Each
   statement of the function takes a new snapshot, so with `for share` a line added from a second
   device mid-checkout was copied into `order_items` without validation or stock reservation. It also
   serialises with account deletion (deleting the profile locks the row).
4. Lock every cart product `for update` in id order and validate: active, not digital, stock.
5. PT422 empty cart, total > 9e18, more than one currency, physical items without an address.
6. Shipping = currency fee × number of distinct sellers with physical lines.
7. Reserve stock with a guarded update (the safety net under the locks):

```sql
update public.products set stock = stock - v_line.quantity
where id = v_line.product_id and stock >= v_line.quantity;
if not found then
  perform private.raise_api('validation_failed', 'An item in your cart just sold out.');
end if;
```

8. Insert the order, the snapshotted lines (`image_urls[1]`, `price_minor`, title) and one fulfillment
   per seller, delete the cart, return the order id.
9. `exception when unique_violation`: the same key committed concurrently; return that order.

### private.checkout_result(uuid) returns jsonb

Owner only. `{ order: <order_json>, paymentProvider, paymentReference? }`.

### public.checkout(p_idempotency_key text, p_shipping_address jsonb default null) returns jsonb

**Definer**. Execute: authenticated (service_role keeps the default grant but has no `auth.uid()`).
PT401 without a user, then `private.checkout(auth.uid(), ...)` and `checkout_result` in a separate
statement (so the stable reader sees the new rows). Called by the `checkout` Edge Function; calling it
directly is safe but leaves the order without a payment until the function is retried with the same key
or the order expires.

### public.my_order(p_order_id uuid) returns jsonb

**Definer**, stable. Execute: authenticated, service_role. `GET /me/orders/:id` as API `Order` JSON.
PT401 no user, PT404 unless the caller is the buyer.

## Seller hub RPCs (public, definer, authenticated)

| Function | API | Behaviour |
|---|---|---|
| `seller_orders(p_status text default null, p_limit integer default 20, p_cursor text default null) returns jsonb` | `GET /me/seller/orders` | `{ items: [SellerOrder], nextCursor? }`, newest first, limit 1–50. Cursor is opaque `"<created_at ISO µs>_<slice id>"`; pass back `nextCursor` unchanged. PT400 unknown status or bad cursor |
| `seller_update_order(p_order_id uuid, p_status text, p_tracking_number text default null) returns jsonb` | `PATCH /me/seller/orders/:orderId` | PT422 status not shipped / delivered / cancelled; PT404 no slice; PT409 illegal move. Cancelling a paid slice records a refund and settles it inline for `mock`. Returns the `SellerOrder` |
| `seller_stats() returns jsonb` | `GET /me/seller/stats` | `{ activeProducts, inactiveProducts, openOrders (paid + shipped), revenueThisMonthMinor, currency }`; revenue = paid / shipped / delivered slices created this UTC calendar month, in the currency with the most revenue (JOD when none) |

All three start with `private.require_seller()` (PT401 / PT403 / PT404). The pagination core of `seller_orders`:

```sql
select f.id, f.created_at
from public.order_fulfillments f
where f.seller_id = v_seller_id
  and (v_status is null or f.status = v_status)
  and (v_after_ts is null or (f.created_at, f.id) < (v_after_ts, v_after_id))
order by f.created_at desc, f.id desc
limit v_limit + 1          -- one extra row tells us whether there is a next page
```

## Store config and computed fields

| Function | Security | Execute | Use |
|---|---|---|---|
| `store_config() returns jsonb` | **definer**, stable | anon, authenticated, service_role | `GET /store/config`: `{ checkoutEnabled, paymentProvider, currencies: [codes] }`. Definer to read `private.store_settings` |
| `product_count(seller_profiles) returns integer` | invoker | anon, authenticated, service_role | active listings: `seller_profiles?select=*,product_count` |
| `is_owned(products) returns boolean` | invoker | anon, authenticated, service_role | digital + active entitlement of the caller: `products?select=*,is_owned` |
| `refund_pending_minor(orders) returns bigint` | invoker | authenticated, service_role | sum of `refund_minor` of `required` slices: `orders?select=*,refund_pending_minor` |

A function whose single argument is a table row type becomes a **computed field** in PostgREST: you
select it like a column.

## Payments (public, definer, service_role only)

| Function | Called by | Behaviour |
|---|---|---|
| `store_record_payment_reference(p_order_id uuid, p_reference text) returns jsonb` | `checkout` | sets `payment_reference` only if still null (first writer wins); returns `{ paymentReference, status }`. PT400 empty reference, PT404 unknown order |
| `store_mark_order_paid(p_order_id uuid) returns text` | `checkout` confirm-payment | `private.mark_order_paid` |
| `store_cancel_unpaid_order(p_order_id uuid) returns boolean` | `checkout` confirm-payment (declined) | `private.cancel_unpaid_order` |
| `store_apply_payment_event(p_provider, p_event_id, p_type, p_outcome, p_order_id uuid, p_payment_reference, p_payload jsonb) returns jsonb` | `payment-webhook` | see below |
| `store_pending_refunds(p_limit integer default 50) returns table (slice_id, order_id, amount_minor, currency, payment_provider, payment_reference)` | `settle-refunds` | `required` slices, oldest `updated_at` first, limit 1–500 |
| `store_mark_slice_refunded(p_slice_id uuid) returns boolean` | `settle-refunds` | `private.mark_slice_refunded` |
| `store_expire_pending_orders() returns integer` | manual / scheduler alternative to pg_cron | `private.expire_pending_orders(100)` |

`store_apply_payment_event`, the exactly-once core:

```sql
insert into private.payment_events (provider, event_id, type, order_id, payload)
values (p_provider, p_event_id, coalesce(p_type, ''), v_order_id, coalesce(p_payload, '{}'::jsonb))
on conflict (provider, event_id) do nothing
returning id into v_inserted;

if v_inserted is null then
  return pg_catalog.jsonb_build_object('received', true, 'duplicate', true);
end if;
```

Before that: PT404 if `p_provider` is not the active provider or is `disabled`; PT400 bad outcome or empty
event id; the order is resolved by `p_order_id` (same provider) then by reference; PT409 when a
non-`ignored` event has no resolvable order (nothing is recorded, so the provider retries). After the
insert: `succeeded` → `mark_order_paid` (a PT409 for a closed order is caught and logged as a `WARNING`:
money must be refunded by hand); `failed` → `cancel_unpaid_order`. Returns `{ received: true, duplicate }`.

### private.expire_pending_orders(p_limit integer default 100) returns integer

Owner only (pg_cron runs it; job `dalil-expire-pending-orders`, scheduled by `20261120003030` on Supabase). Cancels `pendingPayment` orders older than `store_settings.order_payment_timeout`,
restoring stock, up to `p_limit` per run:

```sql
select o.id into v_order
from public.orders o
where o.status = 'pendingPayment' and o.created_at < v_cutoff
order by o.created_at, o.id
limit 1
for update skip locked;
```

`skip locked` means two runs never block each other or cancel twice, and an order being paid right now
(locked by `mark_order_paid`) is skipped this round.

## Entitlements (StoreKit)

| Function | Security | Execute | Purpose |
|---|---|---|---|
| `private.active_entitlements_json(uuid) returns jsonb` | invoker | owner | API `[Entitlement]`, newest first |
| `private.log_app_store_transaction(uuid, jsonb, text)` | invoker | owner | insert into `app_store_transactions`, `on conflict (transaction_id) do nothing` |
| `private.upsert_entitlement(p_user_id uuid, p_tx jsonb) returns uuid` | invoker | owner | PT422 unknown / inactive App Store product; newer-wins upsert; returns the owner's user id |
| `public.store_grant_apple_entitlement(p_user_id uuid, p_transaction jsonb) returns jsonb` | **definer** | service_role | `POST /me/entitlements/apple` after JWS verification |
| `public.store_apply_app_store_notification(p_notification_uuid, p_type, p_subtype, p_transaction jsonb, p_payload jsonb) returns jsonb` | **definer** | service_role | App Store Server Notifications v2 |

`upsert_entitlement`, the newer-wins rule:

```sql
insert into public.entitlements as e (user_id, product_id, app_store_product_id, original_transaction_id,
  transaction_id, purchased_at, latest_purchase_at, expires_at, revoked_at, environment)
values (...)
on conflict (original_transaction_id) do update set
  product_id = excluded.product_id, app_store_product_id = excluded.app_store_product_id,
  transaction_id = excluded.transaction_id, latest_purchase_at = excluded.latest_purchase_at,
  expires_at = excluded.expires_at, revoked_at = excluded.revoked_at, environment = excluded.environment
where e.user_id = excluded.user_id
  and excluded.latest_purchase_at >= e.latest_purchase_at
returning e.user_id into v_owner;
```

The `where` on `do update` means: only the same user, and only a transaction at least as new as the stored
one, can change the row. If nothing was written, the function looks up the existing owner, so the caller
can tell "someone else owns this purchase".

`store_grant_apple_entitlement` errors: PT401 unknown user; PT422 missing `originalTransactionId` /
`transactionId` / `productId` / `purchaseDate` or unknown product; PT403 `appAccountToken` is another
user's id; PT409 the purchase is linked to another account. Returns the user's active entitlements.

`store_apply_app_store_notification`: insert into the notification log `on conflict (notification_uuid) do
nothing` (a duplicate returns `{ duplicate: true, outcome: "duplicate" }`). Owner = existing entitlement's
user, else the `appAccountToken` if it is a Dalil user id. Then: no transaction → `ignored`; no owner →
`unmatched`; `REFUND` / `REVOKE` → set `revoked_at` (`revoked` / `unchanged`); `REFUND_REVERSED` → clear it
(`restored` / `unchanged`); anything else → `upsert_entitlement` (`applied`, or `unknown_product` when it
raises PT422). Logs the transaction and stores the outcome. PT400 empty UUID.

## Account deletion trigger

`private.store_before_profile_delete()`: **definer**, `before delete on public.profiles`. Fires inside
the `auth.users` cascade, in the same transaction:

1. Each of the user's `pendingPayment` orders → `cancel_unpaid_order` (stock restored).
2. If the user is a seller: every other buyer's `pendingPayment` order with a slice of this seller →
   `cancel_unpaid_order` (since `20261120003000`; before, the order stayed payable with a seller-less
   slice that could never ship, be cancelled or refunded). Then each `paid` slice →
   `cancel_paid_slice` + `settle_inline_refund`.
3. Redact the address of the user's orders to `{fullName:"", phone:"", line1:"", city, country}`.

Then the FK actions run: cart, seller profile (→ products), settings, posts, likes, achievements and
entitlements are deleted; orders, slices and lines stay with `buyer_id` / `seller_id` / `product_id` null.

---

## AI chat (service role)

Migration `20261202001000`. All three are `security definer`, `search_path = ''`, and executable only by
`service_role` (the `ai-chat` Edge Function).

### match_knowledge_chunks(query_embedding vector(1536), match_count int default 6, filter_place_id uuid default null, filter_lang text default null)

Returns `id, place_id, place_slug, place_name, lang, source, heading, content, similarity` (1 − cosine
distance). Takes the `match_count × 4` nearest chunks over the HNSW index (only that place plus general
chunks when `filter_place_id` is set), then orders chunks in `filter_lang` first and by distance, and
returns `match_count` (1–20).

### ai_chat_start(p_user_id, p_message, p_conversation_id default null, p_place_id default null, p_daily_limit default 30, p_history_limit default 10) returns jsonb

In one transaction: validates the message (1–1000 characters after trimming, else PT422); upserts today's
`ai_usage` row (Asia/Amman day) with `requests + 1` only while under the limit, otherwise raises **PT429
`rate_limited`** ("You've reached today's limit of N questions. Come back tomorrow!"); creates the
conversation (title = first 120 characters) or checks the given one belongs to the user (PT404); reads the
last `p_history_limit` messages; stores the question. Returns `{ conversationId, history: [{ role, content }] }`
(oldest first, without the new question). The upsert locks the counter row, so two concurrent requests
cannot both take the last slot.

### ai_chat_finish(p_user_id, p_conversation_id, p_content, p_emotion default null, p_model default null, p_input_tokens default 0, p_output_tokens default 0) returns void

Checks ownership (PT404), stores the assistant reply when non-empty (trimmed, ≤ 8000 characters; unknown
emotions become null) and upserts the tokens into the `ai_usage` row of the current Amman day.

### ai_voice_start(p_user_id, p_chars, p_daily_chars default 8000) returns void

Service role (`ai-voice`). PT401 without a user, PT422 unless `p_chars` is 1–1000. Adds `p_chars` to
`voice_chars` of today's (Asia/Amman) `ai_usage` row only while the total stays within `p_daily_chars`,
otherwise raises **PT429 `rate_limited`** and counts nothing. Runs before any OpenAI call.

### ai_voice_finish(p_user_id, p_output_tokens default 0) returns void

Service role (`ai-voice`). Adds the audio tokens OpenAI reported to `voice_output_tokens` of the current
Amman day.

### ai_transcribe_start(p_user_id, p_seconds, p_daily_seconds default 600) returns void

Service role (`ai-transcribe`). PT401 without a user, PT422 unless `p_seconds` is 1–60. Adds `p_seconds`
(the recording's length, rounded up) to `transcribe_seconds` of today's (Asia/Amman) `ai_usage` row only
while the total stays within `p_daily_seconds`, otherwise raises **PT429 `rate_limited`** and counts
nothing. Runs before any OpenAI call.

---

## Edge Functions

Deno / TypeScript in `supabase/functions/`. Shared code in `_shared/`. Every error response is
`{ error: true, code, reason }` (`_shared/http.ts`). URL: `https://<project-ref>.supabase.co/functions/v1/<name>`.
None of them has run on Supabase yet: they were only syntax-checked (no Deno locally).

### Shared code

| File | Contents |
|---|---|
| `_shared/http.ts` | `ApiError` (codes include `rate_limited` → 429); `fromPostgrest` maps `PTnnn` → status + hint, `42501` → 403, `23514` / `22P02` / `23503` → 422, `23505` → 409, anything else → 500; `serve`, `json`, `readJson` (400 on malformed JSON), `isUuid` (shared by checkout, delete-account, mock), `timingSafeEqual` |
| `_shared/supabase.ts` | `adminClient()` (service role key), `userClient(req)` (caller's JWT, RLS applies), `requireUser(req)` (validates the token with `auth.getUser`, 401 otherwise), `rpc()`, `storeConfig()` (calls `store_config`) |
| `_shared/payments/provider.ts` | the `PaymentProvider` interface: `createPayment`, `payment`, `confirm`, `parseWebhook`, `refund` |
| `_shared/payments/registry.ts` | picks the provider from `store_config().paymentProvider`; `mock` refused when `DALIL_ENV=production` or `PAYMENT_WEBHOOK_SECRET` < 32 bytes |
| `_shared/payments/mock.ts` | dev provider: reference `mock_<orderId>`, confirm succeeds unless `providerReference == "fail"`, webhook signed `X-Mock-Signature: hex(HMAC-SHA256(secret, raw body))`, refunds at once |
| `_shared/payments/disabled.ts` | production default: checkout 503, webhooks 404, refunds `unsupported` |
| `_shared/apple.ts` | StoreKit 2 JWS verification: ES256, 3-cert x5c chain, root byte-equal to the pinned Apple Root CA G3 (SHA-256 checked), Apple OIDs on leaf / intermediate, validity at `signedDate`, then bundle id and environment. Accepted environments: Sandbox always; Production only when `APPLE_APP_APPLE_ID` is set; Xcode only when `APPLE_ALLOW_XCODE_TRANSACTIONS=true` and not production (Xcode JWS is not signature-checked). No OCSP |

### checkout

| | |
|---|---|
| Routes | `POST /checkout` and `POST /checkout/orders/:orderId/confirm-payment` |
| Auth | `verify_jwt = true`; user JWT validated again with `requireUser` |
| Secrets | `PAYMENT_WEBHOOK_SECRET` (mock), `DALIL_ENV` |
| SQL | `store_config` (admin), `checkout` (as the user), `store_record_payment_reference` (admin), `orders` select (as the user, RLS), `my_order` (as the user), `store_mark_order_paid` / `store_cancel_unpaid_order` (admin) |

`POST /checkout` input / output:

```json
{ "idempotencyKey": "9c1d…", "shippingAddress": { "fullName": "…", "phone": "…", "line1": "…", "line2": "…", "city": "Amman", "country": "JO", "postalCode": "…" } }
```

→ `201 { "order": Order, "payment": { "provider": "mock", "status": "requiresAction", "clientSecret": "mock_<id>" } }`.
503 when the provider is `disabled`; 422 bad key; 400 non-object address; 402 when the provider cannot
create the payment (retry with the same key). A replay with a stored reference returns the existing payment.

`POST /checkout/orders/:orderId/confirm-payment` input `{ "providerReference": "…" }` (optional) →
`200 Order`. Already paid / shipped / delivered → the order; cancelled / refunded → 409; no active payment
→ 402; declined → order cancelled, stock restored, 402.

### payment-webhook

| | |
|---|---|
| Route | `POST /payment-webhook/:provider` |
| Auth | `verify_jwt = false`; the provider verifies its signature on the raw body (401 otherwise) |
| Secrets | `PAYMENT_WEBHOOK_SECRET` (mock) |
| SQL | `store_apply_payment_event` (admin) |

Body ≤ 256 KB. Mock body: `{ "id": "evt_1", "type": "payment.succeeded" | "payment.failed" | other, "reference": "mock_<id>", "orderId": "<uuid>" }`.
→ `200 { "received": true, "duplicate": false }`; 404 unknown / disabled provider; 409 order not resolvable yet.

### settle-refunds

| | |
|---|---|
| Route | `POST /settle-refunds` (no body) |
| Auth | `verify_jwt = false`; requires `Authorization: Bearer <SUPABASE_SERVICE_ROLE_KEY>` or `X-Cron-Secret: <CRON_SECRET>` (≥ 32 chars), compared in constant time |
| Secrets | `CRON_SECRET`, `SUPABASE_SERVICE_ROLE_KEY` (injected) |
| SQL | `store_pending_refunds(50)`, `store_mark_slice_refunded` (admin) |

→ `200 { "checked", "refunded", "pending", "skipped", "failed" }`. Slices paid through another provider, or
any slice while `disabled`, are skipped and stay `required`.

### apple-entitlements

| | |
|---|---|
| Route | `POST /apple-entitlements` |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | `APPLE_BUNDLE_ID` (required), `APPLE_APP_APPLE_ID`, `APPLE_ALLOW_XCODE_TRANSACTIONS`, `DALIL_ENV` |
| SQL | `store_grant_apple_entitlement(p_user_id, p_transaction)` (admin) |

Input `{ "signedTransaction": "<JWS, 1–32768 chars>" }` → `200 [Entitlement]` (all of the caller's active
entitlements). 422 failed verification or unknown product; 403 `appAccountToken` of another user; 409 linked
to another account. The transaction passed to SQL has `originalTransactionId`, `transactionId`, `bundleId`,
`productId`, `purchaseDate`, `originalPurchaseDate`, `expiresDate?`, `revocationDate?`, `appAccountToken?`
(lower-cased), `environment`; dates are ISO-8601 strings.

### app-store-notifications

| | |
|---|---|
| Route | `POST /app-store-notifications` |
| Auth | `verify_jwt = false`; trust comes from the Apple JWS chain |
| Secrets | same Apple secrets |
| SQL | `store_apply_app_store_notification` (admin) |

Input `{ "signedPayload": "<JWS ≤ 65536>" }`. Verifies the outer payload (and in Production the
`appAppleId`), then the embedded `signedTransactionInfo`. → `200 { "received": true, "duplicate", "outcome" }`;
400 on a payload that fails verification.

### delete-account

| | |
|---|---|
| Route | `POST /delete-account` (no body) |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | none beyond the injected keys |
| SQL | none directly: `auth.admin.deleteUser(uid)` deletes `auth.users`, which cascades and fires `store_before_profile_delete` |

Steps: list every bucket, recursively list and remove every object under `<uid>/` (pages and chunks of 100);
then `auth.admin.deleteUser(uid)`; then a best-effort second sweep. → `204`. 401 no session; 500 Storage or
Auth failure (if Storage fails first, nothing was deleted and the call can be retried).

### ai-chat

| | |
|---|---|
| Route | `POST /ai-chat`, body `{ message, conversationId?, placeId?, language? }` (`placeId` = uuid or slug) |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | `OPENAI_API_KEY` (required); optional `OPENAI_CHAT_MODEL` (`gpt-6-luna`), `OPENAI_EMBEDDING_MODEL` (`text-embedding-3-small`), `OPENAI_REASONING_EFFORT` (`none`), `AI_DAILY_LIMIT` (30), `AI_MAX_OUTPUT_TOKENS` (600) |
| SQL | `ai_chat_start`, `match_knowledge_chunks`, `ai_chat_finish` (admin client) |

Steps: `ai_chat_start` (cap, conversation, history) → embed the question → `match_knowledge_chunks` for
the place (5) and general (4), merged to at most 7 with similarity ≥ 0.2 → OpenAI Responses API stream
with the grounded prompt → `ai_chat_finish`. Response: `text/event-stream` with `meta`, `delta`…, then
`done { conversationId, emotion }` or `error { error, code, reason }`. The model's trailing
`<<emotion:…>>` tag is stripped from the text. Errors before the stream starts are JSON: 400/422 bad
input, 401 no session, 404 unknown conversation, **429 daily limit**, 500 missing `OPENAI_API_KEY`.
Tests: `deno test supabase/functions/ai-chat/`.

### ai-voice

| | |
|---|---|
| Route | `POST /ai-voice`, body `{ text, language? }` (`text` ≤ 1000 characters; the app sends one or a few sentences) |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | `OPENAI_API_KEY` (required, shared with `ai-chat`); optional `OPENAI_VOICE_MODEL` (`gpt-realtime-2.1-mini`), `OPENAI_VOICE` (`marin`), `AI_VOICE_DAILY_CHARS` (8000), `ELEVENLABS_API_KEY` (Arabic voice; without it OpenAI speaks Arabic too), `ELEVENLABS_MODEL` (`eleven_flash_v2_5`), `ELEVENLABS_VOICE_AR` (Farah) |
| SQL | `ai_voice_start`, `ai_voice_finish` (admin client) |

Steps: `ai_voice_start` (daily allowance) → Arabic text goes to the ElevenLabs streaming endpoint
(`pcm_24000`, place names sent with their vowels). English, and Arabic when ElevenLabs fails before
its first audio, goes to a short OpenAI Realtime WebSocket session used as text-to-speech (`session.update` with audio-only output, PCM 24 kHz, read-verbatim instructions;
`response.create` out of band) → audio deltas streamed back as they arrive → `ai_voice_finish`.
Response: `audio/pcm;rate=24000;channels=1`, raw signed 16-bit little-endian. Errors before the first
audio are JSON: 401, 422, **429 daily voice limit**, 503 OpenAI unavailable / key missing. A stream that
breaks later just ends; the app speaks the rest with the on-device voice.
Tests: `deno test supabase/functions/ai-voice/`.

### ai-transcribe

| | |
|---|---|
| Route | `POST /ai-transcribe?language=en\|ar`, body: the recording as 16-bit PCM WAV (`audio/wav`, ≤ 30 s, ≤ 3 MB) |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | `OPENAI_API_KEY` (required); optional `OPENAI_TRANSCRIBE_MODEL` (`gpt-transcribe`), `AI_TRANSCRIBE_DAILY_SECONDS` (600) |
| SQL | `ai_transcribe_start` (admin client) |

The ears of the iPhone's oryx and the Apple Watch (watchOS has no Speech framework). Steps: parse the WAV header (length) →
`ai_transcribe_start` (daily allowance) → OpenAI `/v1/audio/transcriptions` with `keywords[]` (place
names) and `languages[]` (the app's language first, then the other) → `{ text }` (`""` when nothing was
understood). Errors: 401, 422 not a WAV / too long, **429 daily listening limit**, 503 OpenAI unavailable.
Tests: `deno test supabase/functions/ai-transcribe/`.

### watch-session

| | |
|---|---|
| Route | `POST /watch-session` (no body) → `{ tokenHash, userId }` |
| Auth | `verify_jwt = true` + `requireUser` |
| Secrets | none (service role only) |

Signs the user's Apple Watch in through the iPhone: looks the user up (`auth.admin.getUserById`) and
makes a magic link with `auth.admin.generateLink({ type: "magiclink", email })` (no email is sent). The
phone hands the hashed token to the watch over WatchConnectivity; the watch verifies it once
(`verifyOTP(tokenHash, type: magiclink)`) and gets its own session. The token is single-use and expires
with the project's OTP expiry. Errors: 401, 422 account without email, 503 Auth trouble.
Tests: `deno test supabase/functions/watch-session/`.
