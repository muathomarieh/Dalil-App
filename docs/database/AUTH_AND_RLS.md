# Auth, grants and RLS

Who can do what, and the exact SQL that enforces it. Three layers decide every request:

1. **Grants** (table, column and function privileges): may this Postgres role touch this table /
   column / function at all? Failing here gives SQLSTATE `42501` (`permission denied`).
2. **RLS policies**: which rows may it see or change? Failing here usually gives **0 rows** (select,
   update, delete), or `42501` for an insert that breaks `with check`.
3. **Triggers and check constraints**: is the new data valid? Failing gives `23514` or a Store `PTnnn` code.

## Two kinds of "role"

| Name | What it is | Where it lives |
|---|---|---|
| `anon`, `authenticated`, `service_role` | **Postgres roles.** PostgREST switches to one of them per request based on the JWT (`role` claim). Grants and policies are written for these. | Supabase |
| `traveler`, `business`, `admin` | **App role.** A column, `public.profiles.role`. Policies read it through `private.current_user_role()` / `private.is_admin()`. | Dalil |

A signed-in Business seller is Postgres role `authenticated` **and** app role `business`.

## Auth model

### Providers (supabase/config.toml)

| Setting | Value | Why |
|---|---|---|
| Email sign-up | on, `enable_confirmations = true`, min password 8 | unconfirmed accounts cannot sign in |
| Apple | on, `client_id = env(SUPABASE_AUTH_EXTERNAL_APPLE_CLIENT_ID)` (bundle id `com.eightbitbiss.Dalil`), `skip_nonce_check = false` | native `signInWithIdToken`; the nonce must match |
| Google | on, `client_id = env(SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID)` (the iOS OAuth client id), `skip_nonce_check = false` | GoogleSignIn + `signInWithIdToken` |
| Anonymous sign-ins | off | |
| Manual identity linking | off (`enable_manual_linking = false`) | |
| `jwt_expiry` | `900` (15 minutes) | same as the old API |
| Refresh tokens | `enable_refresh_token_rotation = true`, `refresh_token_reuse_interval = 10` | every refresh issues a new refresh token; a reused one is accepted only within 10 s |
| Redirect URL | `com.eightbitbiss.Dalil://login-callback` | |

Hosted projects do **not** read `config.toml`: set the same values in the dashboard
([MANUAL_STEPS.md](MANUAL_STEPS.md)). The access token is a Supabase JWT with `sub` = user id and
`role` = `authenticated`. There is no custom app-role claim (no access-token hook); policies look the
role up in `profiles` instead.

### Sign-up: auth.users → profiles

Supabase Auth inserts into `auth.users`. The trigger `on_auth_user_created` (after insert) runs
`private.handle_new_user()` (security definer) which inserts the `profiles` row and the `user_settings` row.

- `raw_user_meta_data` is **user-controlled**, so only `displayName` / `display_name` / `full_name` /
  `name` and `userType` / `user_type` are read.
- `userType` must be `traveler` or `business` (any case). Anything else, including `admin`, means
  "not chosen": the profile becomes `Traveler` with `user_type_chosen_at = null`.
- `role` is derived from the type (`lower(user_type)`), so sign-up can never produce `admin`.
- Display name fallback order: displayName → display_name → full_name → name → email local part → `Explorer`,
  cut to 50 characters.

Email sign-up sends `options.data = { displayName, userType }`, so the type is chosen at once.

### Apple / Google first sign-in: set_user_type

`signInWithIdToken` cannot carry metadata, so a fresh social account is created as `Traveler` with
`user_type_chosen_at = null`. The app then calls `rpc/set_user_type` once:

```sql
update public.profiles
   set user_type = chosen,
       role = case when role = 'admin' then role else pg_catalog.lower(chosen) end,
       user_type_chosen_at = now()
 where id = (select auth.uid())
   and user_type_chosen_at is null;
```

A second call changes nothing and returns the current type (the API's "ignored for existing users").
Passing anything but Traveler / Business raises `23514`. It never grants `admin`.

### Admins

`admin` is set by hand with the service role or the SQL editor:

```sql
update public.profiles set role = 'admin' where id = '<user uuid>';
```

The check `role = 'admin' or role = lower(user_type)` allows it. To demote, set `role` back to
`lower(user_type)`.

### JWT expiry and refresh

Access tokens live 15 minutes. supabase-swift refreshes them with the refresh token; refresh tokens
rotate. After `delete-account` the old access token stays valid until it expires, which is why that
function sweeps Storage a second time and the app must sign out locally.

## Grants

### The Supabase default, and why every migration starts with `revoke all`

Supabase grants **all privileges on every new table and function in `public`** to `anon`,
`authenticated` and `service_role` (default privileges; the local shim reproduces this). That is too
broad, so each migration does:

```sql
revoke all on public.profiles from anon, authenticated;
grant all on public.profiles, public.user_settings to service_role;
grant select (id, display_name, avatar_path, level) on public.profiles to anon;
...
```

For functions, Postgres also grants `execute` to `PUBLIC` by default, so each function gets
`revoke execute ... from public` (and from `anon` / `authenticated` where needed) followed by explicit grants.

The `private` schema is not exposed by PostgREST (`config.toml [api].schemas = ["public", "graphql_public"]`).
API roles have `usage` on it only so policies and generated columns can call a few helpers.

### Column-level grants

| Table | anon | authenticated |
|---|---|---|
| `profiles` | select `id, display_name, avatar_path, level` | select every column **except `role`**; update `display_name, bio, avatar_path` |
| `user_settings` | none | select all; update the 6 setting columns |
| `posts` | select | select; insert `title, text, hashtags, category, place_id, location, image_paths`; update `title, text, hashtags, category, location`; delete |
| `post_likes` | select (sees 0 rows) | select, delete; insert `post_id` |
| `user_achievements` | none | select; insert `user_id, achievement_id, earned_at`; delete (policies allow only admins) |
| `seller_profiles` | select | select; insert `user_id, store_name, bio, logo_url, cover_url, city`; update `store_name, bio, logo_url, cover_url, city` |
| `products` | select | select; insert `seller_id, kind, category, title, description, price_minor, currency, image_urls, stock, place_id, city, is_active`; update the same minus `seller_id` |
| `cart_items` | none | select, delete; insert `user_id, product_id, quantity`; update `product_id, quantity` |
| `places`, `ar_experiences`, `achievements` | select | select, insert, update, delete (policies allow only admins) |
| `store_currencies` | select | select |
| `orders`, `order_items`, `order_fulfillments`, `entitlements` | none | select |
| views `posts_feed` / `active_entitlements` | select / none | select / select |

What the column grants protect: `role`, `user_type`, XP and stats on profiles; `author_id` and
`likes_count` on posts; `rating`, `review_count`, `is_verified` on sellers; `rating`, `review_count`,
`app_store_product_id` on products; `user_id` on settings / likes. Defaults such as
`author_id default auth.uid()` still apply because a default needs no column privilege.

### Why `select *` on profiles fails

`select *` expands to every column, including `role`, which `authenticated` has no privilege on.
Postgres checks privileges for the whole statement, so it fails with `42501 permission denied for table
profiles` instead of silently dropping the column. Same for `anon` selecting `bio`. Always list columns:

```
GET /rest/v1/profiles?id=eq.<uid>&select=id,user_type,display_name,bio,avatar_path,current_xp,level,next_level_xp,current_title,stamps_collected,places_visited,created_at,updated_at
```

This also applies to `update ... returning *`: a PATCH with `Prefer: return=representation` must name
its `select=` columns. Read the caller's own role with `private.current_user_role()` (SQL only); the app
uses `user_type`.

### Function grants

Summary (full list in [FUNCTIONS.md](FUNCTIONS.md)):

| Callable by | Functions |
|---|---|
| anon + authenticated | `search_places`, `list_posts`, `store_config`, computed fields `product_count`, `is_owned` |
| authenticated only | `like_post`, `unlike_post`, `set_user_type`, `checkout`, `my_order`, `seller_orders`, `seller_update_order`, `seller_stats`, `refund_pending_minor` |
| service_role only | `store_record_payment_reference`, `store_mark_order_paid`, `store_cancel_unpaid_order`, `store_apply_payment_event`, `store_pending_refunds`, `store_mark_slice_refunded`, `store_grant_apple_entitlement`, `store_apply_app_store_notification`, `store_expire_pending_orders` |

`service_role` also keeps the Supabase default `execute` on the "authenticated" functions; they check
`auth.uid()` and refuse without a user. `public.delete_my_account()` no longer exists (dropped in
`20261120003000`); account deletion is the `delete-account` Edge Function.

Postgres grants `EXECUTE` to `PUBLIC` on every new function, and a per-schema
`alter default privileges ... revoke` cannot undo that, so every function revokes it explicitly.
`core_rls_test.sql` asserts that no `public` / `private` function is executable by `PUBLIC` and that
`anon` can execute only this allowlist: `search_places`, `list_posts`, `store_config`, `product_count`,
`is_owned`, and the private helpers policies / generated columns / validation triggers evaluate as the
caller (`array_text`, `search_terms`, `prefix_tsquery`, `search_phrase`, `current_user_role`,
`is_admin`, `post_likes_in_window`, `raise_api`).

## RLS policies

RLS is enabled on every public and private table. Conventions: one policy per action, always scoped
`to anon` / `to authenticated`, `auth.uid()` wrapped as `(select auth.uid())` so it is evaluated once per
query instead of once per row, and `update` policies always have both `using` (which rows you may
target) and `with check` (what the row must look like afterwards).

`service_role` has `bypassrls` and is not listed below: it reads and writes everything it has grants on.
Definer functions are owned by the migration owner, which owns the tables, so they are not subject to RLS either.

### profiles

```sql
create policy profiles_select_anon on public.profiles
  for select to anon using (true);
create policy profiles_select_authenticated on public.profiles
  for select to authenticated using (true);
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));
```

- Anyone may read every profile row; column grants decide which columns (anon: summary only).
- A signed-in user may update only their own row (and only the 3 granted columns).
- No insert / delete policy: rows come from the sign-up trigger and leave through the `auth.users` cascade.

### user_settings

```sql
create policy user_settings_select_own on public.user_settings
  for select to authenticated using (user_id = (select auth.uid()));
create policy user_settings_update_own on public.user_settings
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
```

- Users read and change only their own settings. Nobody else, not even other signed-in users, sees them.

### places and ar_experiences

The same four policies on both tables (shown for `places`):

```sql
create policy places_select_all on public.places for select to anon, authenticated using (true);
create policy places_insert_admin on public.places for insert to authenticated
  with check ((select private.is_admin()));
create policy places_update_admin on public.places for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy places_delete_admin on public.places for delete to authenticated
  using ((select private.is_admin()));
```

- Everyone, signed in or not, reads places and AR experiences.
- Only an admin inserts, updates or deletes them.

### achievements

`achievements_select_all`, `achievements_insert_admin`, `achievements_update_admin`,
`achievements_delete_admin`: identical in shape to `places`. Everyone reads the catalog; only admins change it.

### user_achievements

```sql
create policy user_achievements_select_own on public.user_achievements for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy user_achievements_insert_admin on public.user_achievements for insert to authenticated
  with check ((select private.is_admin()));
create policy user_achievements_delete_admin on public.user_achievements for delete to authenticated
  using ((select private.is_admin()));
```

- You see only your own earned achievements; an admin sees all.
- Only an admin grants or revokes (the XP triggers then adjust `current_xp`). A user cannot self-grant.

### photo_challenge_completions

```sql
create policy photo_challenge_completions_select_own on public.photo_challenge_completions for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
```

- Select only (no client insert / update / delete grants). Rows come from `public.complete_photo_challenge()`
  (security definer, always for `auth.uid()`).

### place_reviews

```sql
create policy place_reviews_select_authenticated on public.place_reviews for select to authenticated using (true);
create policy place_reviews_insert_own on public.place_reviews for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy place_reviews_update_own on public.place_reviews for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy place_reviews_delete_own_or_admin on public.place_reviews for delete to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
```

- Signed-in users read every review (also through the `security_invoker` view `place_reviews_feed`); anon
  has no grant.
- Column grants: insert `(place_id, rating, text)` (`user_id` defaults to `auth.uid()`), update
  `(rating, text)`. `places.rating` / `review_count` change only through the triggers.

### posts

```sql
create policy posts_select_all on public.posts for select to anon, authenticated using (true);
create policy posts_insert_own on public.posts for insert to authenticated
  with check (author_id = (select auth.uid()));
create policy posts_update_own on public.posts for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));
create policy posts_delete_own_or_admin on public.posts for delete to authenticated
  using (author_id = (select auth.uid()) or (select private.is_admin()));
```

- Everyone reads posts.
- A signed-in user creates posts only as themselves (`author_id` defaults to them and cannot be set).
- Only the author edits a post; the author or an admin deletes it.

### post_likes

```sql
create policy post_likes_select_own on public.post_likes for select to authenticated
  using (user_id = (select auth.uid()));
create policy post_likes_insert_own on public.post_likes for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy post_likes_delete_own on public.post_likes for delete to authenticated
  using (user_id = (select auth.uid()));
```

- You see, add and remove only your own likes, so nobody can list who liked a post.
- `anon` has `select` (so the `liked_by_me` subquery in `posts_feed` compiles) but no policy, so it sees 0 rows.

### store_currencies

```sql
create policy store_currencies_select on public.store_currencies
  for select to anon, authenticated using (true);
```

- Everyone reads currencies; nobody but the service role writes them.

### seller_profiles

```sql
create policy seller_profiles_select on public.seller_profiles
  for select to anon, authenticated using (true);
create policy seller_profiles_insert_own on public.seller_profiles
  for insert to authenticated
  with check (user_id = (select auth.uid()) and (select private.current_user_role()) = 'business');
create policy seller_profiles_update_own on public.seller_profiles
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and (select private.current_user_role()) = 'business');
```

- Everyone reads storefronts.
- Only a user whose database role is `business` creates their own storefront, and only for themselves.
- Only the owner, still `business`, edits it. No client deletes a storefront.

### products

```sql
create policy products_select on public.products
  for select to anon, authenticated using (true);
create policy products_insert_own_seller on public.products
  for insert to authenticated
  with check (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    and (select private.current_user_role()) = 'business');
create policy products_update_own_seller on public.products
  for update to authenticated
  using (seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid())))
  with check (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    and (select private.current_user_role()) = 'business');
```

- Everyone reads every product, including inactive ones (carts and order history still render them).
- A Business user creates and edits listings only under their own storefront.
- Digital items have `seller_id is null`, so no client can ever match them; only the service role writes them.
- No delete policy: "delete a listing" is `update products set is_active = false`.

### cart_items

```sql
create policy cart_items_select_own on public.cart_items
  for select to authenticated using (user_id = (select auth.uid()));
create policy cart_items_insert_own on public.cart_items
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy cart_items_update_own on public.cart_items
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy cart_items_delete_own on public.cart_items
  for delete to authenticated using (user_id = (select auth.uid()));
```

- Each user reads and changes only their own cart. Guests have no cart on the server.

### orders, order_items, order_fulfillments

```sql
create policy orders_select_buyer on public.orders
  for select to authenticated
  using (buyer_id = (select auth.uid()) or (select private.is_admin()));

create policy order_items_select_party on public.order_items
  for select to authenticated
  using (
    order_id in (select o.id from public.orders o where o.buyer_id = (select auth.uid()))
    or seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    or (select private.is_admin()));

create policy order_fulfillments_select_party on public.order_fulfillments
  for select to authenticated
  using (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    or order_id in (select o.id from public.orders o where o.buyer_id = (select auth.uid()))
    or (select private.is_admin()));
```

- The buyer reads their orders, all their lines and all slices. An admin reads everything.
- A seller reads only their own lines and their own slices, **not** the `orders` row. Sellers get the
  shipping address through `public.seller_orders()`, which builds it with definer rights.
- No insert / update / delete policies: every change goes through definer functions.

### entitlements

```sql
create policy entitlements_select_own on public.entitlements
  for select to authenticated using (user_id = (select auth.uid()));
```

- You read only your own purchases. Only the service role (via the Apple Edge Functions) writes them.

### AI chat: ai_conversations, ai_messages, ai_usage, knowledge_chunks

```sql
create policy ai_conversations_select_own on public.ai_conversations for select to authenticated
  using (user_id = (select auth.uid()));
create policy ai_conversations_delete_own on public.ai_conversations for delete to authenticated
  using (user_id = (select auth.uid()));
create policy ai_messages_select_own on public.ai_messages for select to authenticated
  using (exists (select 1 from public.ai_conversations c
                 where c.id = conversation_id and c.user_id = (select auth.uid())));
create policy ai_usage_select_own on public.ai_usage for select to authenticated
  using (user_id = (select auth.uid()));
```

- You read your own chats and usage and may delete your own conversations (messages cascade).
- No insert / update policies or grants: only the `ai-chat` Edge Function writes, through the
  service-role functions `ai_chat_start` / `ai_chat_finish` (and `ai-voice` through `ai_voice_start` /
  `ai_voice_finish`, `ai-transcribe` through `ai_transcribe_start`), so the daily caps cannot be bypassed.
- The Apple Watch never signs in with a password: `watch-session` (user JWT required) makes a one-time
  magic-link token for the caller only, and the watch verifies it into its own session.
- `knowledge_chunks`: RLS on, no policies, no client grants (service role only).

### Private tables

`private.store_settings`, `private.payment_events`, `private.app_store_transactions`,
`private.app_store_notifications`: RLS enabled, **no policies**, all privileges revoked from
`public`, `anon`, `authenticated`. Only the migration owner (definer functions, SQL editor) touches them.

## Capability matrix

`R` read · `C` create · `U` update · `D` delete · `—` nothing. "Own" means the row belongs to the caller.
`business seller` and `admin` are authenticated users with that app role, on top of the "owner" column.

| Table | anon | authenticated owner | authenticated other user's rows | business seller | admin | service_role |
|---|---|---|---|---|---|---|
| `profiles` | R (4 columns) | R (no `role`), U 3 columns | R (no `role`) | same as owner | same as owner | all |
| `user_settings` | — | R, U | — | same | same | all |
| `places`, `ar_experiences` | R | R | R | R | R C U D | all |
| `achievements` | R | R | R | R | R C U D | all |
| `user_achievements` | — | R | — | R own | R C D all | all |
| `posts` | R | R C U D | R | same | R, D any | all |
| `post_likes` | — (0 rows) | R C D | — | same | same | all |
| `posts_feed` | R | R | R | R | R | R |
| `store_currencies` | R | R | R | R | R | all |
| `seller_profiles` | R | R | R | R C U own | R | all |
| `products` | R | R | R | R C U own listings | R | all |
| `cart_items` | — | R C U D | — | same | same | all |
| `orders` | — | R as buyer | — | R as buyer only | R all | all |
| `order_items`, `order_fulfillments` | — | R as buyer | — | R own lines / slices | R all | all |
| `entitlements`, `active_entitlements` | — | R | — | R own | R own | all |
| `ai_conversations` | — | R D | — | same | same | all |
| `ai_messages`, `ai_usage` | — | R | — | same | same | all |
| `knowledge_chunks` | — | — | — | — | — | all |
| `photo_challenge_completions` | — | R (via `complete_photo_challenge`) | — | same | R all | all |
| `place_reviews`, `place_reviews_feed` | — | R C U D | R | same | R, D any | all |
| private tables | — | — | — | — | — | — (no grants; definer functions only) |

Writes that look missing are deliberate: orders, payments, stock, XP, likes counts and entitlements are
**server-owned** and change only through functions ([FUNCTIONS.md](FUNCTIONS.md)).

## Storage

Bucket policies on `storage.objects`: **one permissive policy per action** (migration
`20261120003010` merged the eleven per-bucket policies of `20261120000600` / `20261120002020`, which made
Postgres evaluate two or three policies per request). `storage.foldername(name)[1]` is the first folder of
the path, which must be the caller's id.

```sql
create policy "dalil buckets: select own" on storage.objects
  for select to authenticated
  using (bucket_id in ('avatars', 'post-images', 'product-images')
         and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "dalil buckets: insert" on storage.objects
  for insert to authenticated
  with check (
    ((storage.foldername(name))[1] = (select auth.uid())::text
     and (bucket_id in ('avatars', 'post-images')
          or (bucket_id = 'product-images' and (select private.current_user_role()) in ('business', 'admin'))))
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin())));

create policy "dalil buckets: update" on storage.objects
  for update to authenticated
  using (
    (bucket_id in ('avatars', 'post-images', 'product-images')
     and (storage.foldername(name))[1] = (select auth.uid())::text)
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin())))
  with check (/* same expression as the insert policy */);

create policy "dalil buckets: delete" on storage.objects
  for delete to authenticated
  using (
    (bucket_id in ('avatars', 'post-images', 'product-images')
     and (storage.foldername(name))[1] = (select auth.uid())::text)
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin())));
```

In plain words:

- A signed-in user uploads, overwrites, lists and deletes files only under `avatars/<their id>/` and
  `post-images/<their id>/`.
- Only Business sellers (or admins) upload or overwrite files in `product-images`, and only under
  `product-images/<their id>/`. Anyone may list or delete their own folder there (so a former seller can
  still clean up).
- Only admins write to `place-images` and `ar-models` (3D models for AR).
- There is deliberately **no public select policy**: the buckets are `public`, so files are served by
  URL (`/storage/v1/object/public/<bucket>/<path>`) without one, and a select-for-everyone policy would
  let anyone list every user's files.
- The tables enforce the same rule: `profiles.avatar_path` must start with `<id>/` (check constraint) and
  each `posts.image_paths` entry must start with `<author_id>/` (trigger).
