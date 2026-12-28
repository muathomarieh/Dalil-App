# Tables and views

Every table and view in the Dalil database, as the migrations in `supabase/migrations/` create them.
Policies are summarised here; the full SQL is in [AUTH_AND_RLS.md](AUTH_AND_RLS.md). Functions and
triggers are explained in [FUNCTIONS.md](FUNCTIONS.md).

Conventions used by every table:

- `id uuid primary key default gen_random_uuid()`, except join tables (composite primary key) and the
  `store_currencies` lookup table (the ISO code is the key).
- `created_at` / `updated_at timestamptz not null default now()`. `updated_at` is kept current by the
  shared `private.set_updated_at()` trigger (listed per table as `*_set_updated_at`).
- Enumerations are `text` + a `check` constraint, not Postgres `enum`, so adding a value is one
  `alter table ... drop constraint / add constraint` in a new migration.
- Money is `bigint` minor units plus an ISO-4217 `currency` (`2500` JOD = 2.500 JOD). Never floats.
- RLS is enabled on every table, public and private.

Contents: [profiles](#publicprofiles) · [user_settings](#publicuser_settings) ·
[places](#publicplaces) · [ar_experiences](#publicar_experiences) · [achievements](#publicachievements) ·
[user_achievements](#publicuser_achievements) · [posts](#publicposts) · [post_likes](#publicpost_likes) ·
[posts_feed (view)](#publicposts_feed-view) · [store_currencies](#publicstore_currencies) ·
[seller_profiles](#publicseller_profiles) · [products](#publicproducts) · [cart_items](#publiccart_items) ·
[orders](#publicorders) · [order_items](#publicorder_items) · [order_fulfillments](#publicorder_fulfillments) ·
[entitlements](#publicentitlements) · [active_entitlements (view)](#publicactive_entitlements-view) ·
[private.store_settings](#privatestore_settings) · [private.payment_events](#privatepayment_events) ·
[private.app_store_transactions](#privateapp_store_transactions) ·
[private.app_store_notifications](#privateapp_store_notifications) · [bug_reports](#publicbug_reports) ·
[AI chat tables](#ai-chat-tables) · [photo_challenge_completions](#publicphoto_challenge_completions) ·
[place_reviews](#publicplace_reviews) · [place_reviews_feed (view)](#publicplace_reviews_feed-view) · [Storage buckets](#storage-buckets)

---

## public.profiles

One app profile per Supabase Auth user. Created automatically by the `on_auth_user_created` trigger on
`auth.users` (see [AUTH_AND_RLS.md](AUTH_AND_RLS.md#sign-up-authusers--profiles)). Holds the API's
`User` / `UserSummary` / `UserStats` fields. Email, password and social identities stay in `auth.users`.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | | PK, FK → `auth.users(id)` **on delete cascade** |
| `user_type` | text | no | `'Traveler'` | `in ('Traveler','Business')` (API wire value) |
| `role` | text | no | `'traveler'` | `in ('traveler','business','admin')`. Not readable or writable by clients |
| `user_type_chosen_at` | timestamptz | yes | | null = a fresh Apple/Google account that may still pick `Business` once |
| `display_name` | text | no | | `char_length between 1 and 50` (trimmed by trigger first) |
| `bio` | text | no | `''` | `char_length <= 300` |
| `avatar_path` | text | yes | | null, or `<id>/...` path in bucket `avatars`, ≤ 1024 chars, no `..` |
| `current_xp` | integer | no | `0` | `>= 0`. Changed only by `private.award_xp()` |
| `level` | integer | no | generated | `greatest(1, current_xp / 100)` **stored** |
| `next_level_xp` | integer | no | generated | `(greatest(1, current_xp / 100) + 1) * 100` **stored** |
| `current_title` | text | no | `'Beginner Explorer'` | |
| `stamps_collected` | integer | no | `0` | `>= 0` |
| `places_visited` | integer | no | `0` | `>= 0` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table constraint `profiles_role_matches_type`: `role = 'admin' or role = lower(user_type)`. A Business
user always has role `business`; only `admin` may differ from the type.

Indexes:

| Index | Serves |
|---|---|
| PK `(id)` | every lookup by user id, policy `id = auth.uid()` |
| `profiles_role_idx (role) where role <> 'traveler'` | finding admins / business users (small partial index) |

Triggers: `profiles_normalize` (before insert / update of `display_name, avatar_path`: trims the name,
blank avatar → null), `profiles_set_updated_at`, `profiles_store_before_delete` (before delete: settles
Store data, see [STORE_FLOWS.md](STORE_FLOWS.md#account-deletion)).

RLS: everyone reads (anon only 4 columns, through column grants); the owner updates `display_name`,
`bio`, `avatar_path`. No insert or delete by clients. → [policies](AUTH_AND_RLS.md#profiles)

## public.user_settings

The API's `UserSettings`, split from `profiles` so other users can never see it.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | | PK, FK → `profiles(id)` **on delete cascade** |
| `notifications_enabled` | boolean | no | `true` | |
| `email_notifications` | boolean | no | `true` | |
| `push_notifications` | boolean | no | `true` | |
| `location_sharing` | boolean | no | `true` | |
| `language` | text | no | `'en'` | `~ '^[a-z]{2,3}(-[A-Za-z0-9]{2,8})?$'` (e.g. `en`, `ar`, `ar-JO`) |
| `is_dark_theme` | boolean | no | `true` | |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: PK only (the policy filters on it). Triggers: `user_settings_set_updated_at`.
RLS: owner select / update only. → [policies](AUTH_AND_RLS.md#user_settings)

## public.places

Points of interest. Public read, admin-managed. No PostGIS: the old server never ran geo queries, so
latitude / longitude are plain `double precision` with range checks.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `slug` | text | no | | unique; `~ '^[a-z0-9]+(-[a-z0-9]+)*$'` (e.g. `qasr-kharana`) |
| `name` | text | no | | 1–200 chars |
| `name_ar` | text | yes | | Arabic name, 1–200 chars; null = app shows `name` |
| `subtitle` | text | no | `''` | |
| `description` | text | no | `''` | |
| `subtitle_ar`, `description_ar`, `address_ar`, `city_ar` | text | yes | | Arabic versions; null = app shows the English column (`20261202000200`) |
| `latitude` | double precision | no | | `between -90 and 90` |
| `longitude` | double precision | no | | `between -180 and 180` |
| `address` | text | no | `''` | |
| `city` | text | no | | |
| `category` | text | no | | `in ('historical','cultural','natural','religious','entertainment','food','shopping')` |
| `images` | text[] | no | `'{}'` | absolute URLs, asset-catalog names or `place-images` paths |
| `rating` | double precision | no | `0` | `between 0 and 5`. **Derived** (since `20261204000300`): average of `place_reviews.rating`, 2 decimals, 0 without reviews |
| `review_count` | integer | no | `0` | `>= 0`. **Derived**: number of `place_reviews` |
| `key_facts` | text[] | no | `'{}'` | |
| `key_facts_ar` | text[] | yes | | Arabic key facts; null = `key_facts` (whole list, not item by item) |
| `opening_hours` | jsonb | no | | must be an object containing all 7 weekday keys; optional `season` `{"from": "MM-DD", "to": "MM-DD"}` for places closed part of the year |
| `pricing` | integer | no | `0` | `>= 0` |
| `accessibility` | boolean | no | `false` | |
| `narration_url_en`, `narration_url_ar` | text | yes | | full public URL of `place-audio/<slug>/narration.<lang>.mp3`; `~ '^https?://'`; null = no narration (Arabic falls back to English, both null hides Listen) (`20261202000300`) |
| `popularity` | double precision | no | generated | `rating * review_count` **stored** |
| `search_vector` | tsvector | no | generated | `simple` config; name + name_ar (A) > subtitle + subtitle_ar (B) > description + description_ar (C); Arabic diacritics and tatweel stripped |
| `search_text` | text | no | generated | `lower()` of name, subtitle, description, name_ar, subtitle_ar, description_ar joined by spaces; Arabic diacritics and tatweel stripped |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes:

| Index | Serves |
|---|---|
| `places_slug_key` unique `(slug)` | seed upserts `on conflict (slug)` |
| `places_created_at_id_idx (created_at desc, id desc)` | `GET /places` keyset (`search_places`, plain `order=created_at.desc,id.desc`) |
| `places_category_feed_idx (category, created_at desc, id desc)` | same, filtered by category |
| `places_popularity_idx (popularity desc, id desc)` | `GET /places/trending` (`order=popularity.desc,id.desc&limit=10`) |
| `places_search_vector_idx` GIN `(search_vector)` | prefix full-text search |
| `places_search_text_trgm_idx` GIN `(search_text gin_trgm_ops)` | infix `like '%…%'` search (Arabic) |

`places_lat_lng_idx (latitude, longitude)` was dropped in `20261120003020`: no query filters by
coordinates. Add a geo index together with the first map / nearby query.

Triggers: `places_set_updated_at`, `places_derive_rating` (before insert / update of `rating`, `review_count`:
overwrites both with the real aggregate of `place_reviews`, so seeds, content loads and admins cannot set
them by hand; the seeded Petra 4.8 / 12000 became the real aggregate). RLS: everyone reads; admins write.
→ [policies](AUTH_AND_RLS.md#places-and-ar_experiences)

## public.ar_experiences

At most one AR experience per place (API `ARExperience`).

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `slug` | text | no | | unique |
| `place_id` | uuid | no | | unique, FK → `places(id)` **on delete cascade** |
| `title` | text | no | | |
| `subtitle` | text | no | `''` | |
| `title_ar`, `subtitle_ar` | text | yes | | Arabic versions; null = English (`20261202000200`) |
| `model_kind` | text | no | | `in ('bundled','remote','placeholder')` |
| `model_reference` | text | yes | | bundle file name or URL |
| `initial_size` | double precision | no | | `> 0` (metres, longest side) |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table check `ar_experiences_model_reference_check`: `(model_kind = 'placeholder') = (model_reference is null)`.
Indexes: unique `(slug)`; unique `(place_id)`, which also indexes the FK and serves `ar_experiences?place_id=eq.x`.
Triggers: `ar_experiences_set_updated_at`. RLS: everyone reads; admins write.

## public.achievements

Achievement catalog (API §5). Reference data: the 12 attraction rows of migration `20261120002000`
(`dead-sea` replaced by `desert-castles` in `20261202000100`) plus 9 rows from `20261204000100`
(photo challenges, reviews, AR, AI guide, level 5; see [FUNCTIONS.md](FUNCTIONS.md#achievements-and-xp-private)
for which are granted automatically). 21 rows.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `slug` | text | no | | unique (natural key for upserts) |
| `title` | text | no | | 1–200 chars |
| `description` | text | no | `''` | |
| `image_url` | text | no | `''` | URL or asset name; `''` = no image |
| `rarity` | text | no | `'common'` | `in ('common','rare','epic','legendary')` |
| `xp_reward` | integer | no | `0` | `>= 0` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `(slug)`; `achievements_list_idx (xp_reward, title)` for `GET /achievements`
(`order=xp_reward.asc,title.asc`). Triggers: `achievements_set_updated_at`. RLS: everyone reads; admins write.

## public.user_achievements

Achievements a user has earned. Join table, written only by the server or an admin.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | | PK part, FK → `profiles(id)` **on delete cascade** |
| `achievement_id` | uuid | no | | PK part, FK → `achievements(id)` **on delete cascade** |
| `earned_at` | timestamptz | no | `now()` | |
| `xp_awarded` | integer | no | `0` | `>= 0`. Snapshot of `xp_reward` at grant time (set by trigger) |

No `id` / `updated_at`: the composite key is the identity and rows are never updated.

Indexes:

| Index | Serves |
|---|---|
| PK `(user_id, achievement_id)` | idempotent grant (`on conflict do nothing`), FK `user_id` |
| `user_achievements_achievement_id_idx (achievement_id)` | FK `achievement_id` (cascade when an achievement is deleted) |
| `user_achievements_user_feed_idx (user_id, earned_at desc, achievement_id desc)` | `GET /me/achievements` order |

Triggers: `user_achievements_snapshot_xp` (before insert), `user_achievements_apply_xp` (after insert /
delete: credits or debits XP). RLS: any signed-in user reads (badges are public on profiles, migration `20261221000200`); admin inserts / deletes; anon has no grant.

## public.posts

Community posts (API §4).

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `author_id` | uuid | no | `auth.uid()` | FK → `profiles(id)` **on delete cascade**. Not client-writable |
| `title` | text | yes | | null or 1–120 chars |
| `text` | text | no | `''` | ≤ 500 chars |
| `hashtags` | text[] | no | `'{}'` | ≤ 10 items (each ≤ 50, normalised by trigger) |
| `category` | text | no | | `in ('trending','historical','food','culture','adventure','personal')` |
| `place_id` | uuid | yes | | FK → `places(id)` **on delete set null** |
| `location` | text | yes | | null or 1–120 chars |
| `image_paths` | text[] | no | `'{}'` | ≤ 4 paths in bucket `post-images`, each under `<author_id>/` |
| `likes_count` | integer | no | `0` | `>= 0`. Maintained by the `post_likes_count` trigger only |
| `comments_count` | integer | no | `0` | `>= 0`. Maintained by the `post_comments_count` trigger only (20261221000100) |
| `search_vector` | tsvector | no | generated | title + hashtags (A), text (B), `simple` config |
| `search_text` | text | no | generated | lower-cased title + hashtags + text |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table check `posts_text_or_image`: `text <> '' or cardinality(image_paths) > 0`.

Indexes:

| Index | Serves |
|---|---|
| `posts_created_at_id_idx (created_at desc, id desc)` | `list_posts` newest feed keyset |
| `posts_author_feed_idx (author_id, created_at desc, id desc)` | profile feed (`p_author_id`), FK `author_id` |
| `posts_place_feed_idx (place_id, created_at desc, id desc) where place_id is not null` | place feed, FK `place_id` |
| `posts_category_feed_idx (category, created_at desc, id desc)` | category chips |
| `posts_search_vector_idx` GIN | prefix full-text search |
| `posts_search_text_trgm_idx` GIN trigram | infix search |

Triggers: `posts_normalize` (before insert / update of content columns), `posts_set_updated_at` (only
on content columns, so a like does not bump `updated_at`). RLS: everyone reads; author inserts /
updates; author or admin deletes.

## public.post_likes

One row per (user, post) like. Visible to the liker only.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | `auth.uid()` | PK part, FK → `profiles(id)` **on delete cascade** |
| `post_id` | uuid | no | | PK part, FK → `posts(id)` **on delete cascade** |
| `created_at` | timestamptz | no | `now()` | |

Indexes: PK `(user_id, post_id)` (idempotent like, `liked_by_me` lookup);
`post_likes_post_created_idx (post_id, created_at)` (FK `post_id` and the trending count of likes per
post inside a 7-day window).

Triggers: `post_likes_count` (after insert / delete: ±1 on `posts.likes_count`). RLS: own rows only.

## public.post_comments

Comments on posts (20261221000100). Public read; signed-in users insert their own; the comment's
author, the post's author or an admin deletes. Never updated by clients.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `post_id` | uuid | no | | FK → `posts(id)` **on delete cascade** |
| `author_id` | uuid | no | `auth.uid()` | FK → `profiles(id)` **on delete cascade**. Not client-writable |
| `text` | text | no | | 1–500 chars after trimming (`post_comments_normalize`) |
| `created_at` | timestamptz | no | `now()` | |

Indexes: `post_comments_post_thread_idx (post_id, created_at, id)` (thread keyset, oldest first; FK
`post_id`), `post_comments_author_idx (author_id)` (FK cascade).

Triggers: `post_comments_normalize` (trim), `post_comments_count` (after insert / delete: ±1 on
`posts.comments_count`). Grants: select to anon / authenticated, insert `(post_id, text)` and delete to
authenticated. View `post_comments_feed` (security invoker) adds the author's `display_name`,
`avatar_path` and `level`. Tests: `supabase/tests/post_comments_test.sql`.

## public.posts_feed (view)

`security_invoker = true`. One row per post in the API `Post` shape: author summary, `place_name`,
`liked_by_me`. Because it runs with the caller's rights, the RLS and column grants of `posts`,
`profiles`, `places` and `post_likes` apply. Used for `GET /posts/:id` (`posts_feed?id=eq.<id>`); lists
use `rpc/list_posts`, which reads this view.

| Column | Source |
|---|---|
| `id`, `author_id`, `title`, `text`, `hashtags`, `category`, `place_id`, `location`, `image_paths`, `likes_count`, `created_at`, `updated_at` | `posts` |
| `author_display_name`, `author_avatar_path`, `author_level` | `profiles` (inner join on `author_id`) |
| `place_name` | `places.name` (left join) |
| `liked_by_me` | `exists (select 1 from post_likes where post_id = p.id and user_id = auth.uid())` |

Grants: select to `anon`, `authenticated`, `service_role`.

---

## public.store_currencies

Lookup table: currencies sellers may price in, plus the flat shipping fee charged once per seller whose
part of an order contains physical goods. Rows are inserted by the migration because checkout depends on them.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `code` | text | no | | PK, `~ '^[A-Z]{3}$'` |
| `minor_unit_digits` | smallint | no | | `between 0 and 3` |
| `shipping_fee_minor` | bigint | no | | `>= 0` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Rows: `JOD` (3 digits, 2500), `USD` (2, 350), `EUR` (2, 350). Triggers: `store_currencies_set_updated_at`.
RLS: everyone reads; nobody but `service_role` writes.

## public.seller_profiles

One storefront per Business user (API `SellerProfile`).

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `user_id` | uuid | no | `auth.uid()` | unique, FK → `profiles(id)` **on delete cascade** |
| `store_name` | text | no | | 1–80 chars (trimmed) |
| `bio` | text | no | `''` | ≤ 500 |
| `logo_url` | text | yes | | ≤ 2048; free string (not validated as a path or URL) |
| `cover_url` | text | yes | | ≤ 2048; same |
| `city` | text | no | | 1–80 |
| `rating` | numeric(3,2) | no | `0` | `between 0 and 5`. Dalil-owned |
| `review_count` | integer | no | `0` | `>= 0`. Dalil-owned |
| `popularity` | numeric | no | generated | `rating * review_count` **stored** |
| `is_verified` | boolean | no | `false` | Dalil-owned |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `seller_profiles_user_id_key (user_id)` (FK, `PUT /me/seller` upsert `on_conflict=user_id`,
policy subqueries); `seller_profiles_top_idx (popularity desc, id desc)` (`/store/home` top sellers).

Triggers: `seller_profiles_normalize`, `seller_profiles_set_updated_at`. RLS: everyone reads; a Business
user inserts / updates their own row. No client delete.

Computed field: `public.product_count(seller_profiles)` → `select=*,product_count`.

## public.products

Everything sold in the Store. Two worlds in one table, kept apart by check constraints:

- `digital`: Dalil's own items, sold **only** through In-App Purchase. No seller, must have an App Store id.
- `physical` / `experience`: Business sellers, paid through the external provider. Must have a seller,
  no App Store id, never a Dalil-only category.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `kind` | text | no | | `in ('physical','experience','digital')` |
| `category` | text | no | | `in ('souvenirs','crafts','food','apparel','tours','workshops','arTours','guides','cosmetics','subscription')` |
| `seller_id` | uuid | yes | | FK → `seller_profiles(id)` **on delete cascade** |
| `title` | text | no | | 1–120 |
| `description` | text | no | `''` | ≤ 2000 |
| `price_minor` | bigint | no | | `between 1 and 1000000000` |
| `currency` | text | no | | FK → `store_currencies(code)` **on delete restrict** |
| `image_urls` | text[] | no | `'{}'` | ≤ 8 (each non-empty, ≤ 2048, checked by trigger) |
| `stock` | integer | yes | | `between 0 and 1000000`; null = unlimited |
| `app_store_product_id` | text | yes | | unique |
| `place_id` | uuid | yes | | FK → `places(id)` **on delete set null** |
| `city` | text | yes | | ≤ 80 |
| `rating` | numeric(3,2) | no | `0` | `between 0 and 5` |
| `review_count` | integer | no | `0` | `>= 0` |
| `popularity` | numeric | no | generated | `rating * review_count` **stored** |
| `is_active` | boolean | no | `true` | `false` = soft-deleted listing |
| `search_vector` | tsvector | no | generated | title (A), description (B), city (C), `simple` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table checks:

```sql
constraint products_digital_is_dalil_iap check (
  (kind = 'digital') = (seller_id is null and app_store_product_id is not null)),
constraint products_non_digital_has_seller check (
  kind = 'digital' or (seller_id is not null and app_store_product_id is null)),
constraint products_stock_physical_only check (kind = 'physical' or stock is null),
constraint products_seller_categories check (
  kind = 'digital' or category not in ('arTours', 'guides', 'subscription'))
```

Why as constraints: they protect App Store compliance from every writer, including the service role and
the SQL editor, not only from the API.

Indexes (the `where is_active` ones are partial: browse never shows inactive rows, so the index skips them):

| Index | Serves |
|---|---|
| unique `(app_store_product_id)` | entitlement lookup by App Store id, reference-data upsert |
| `products_seller_feed_idx (seller_id, created_at desc, id desc)` | seller storefront / seller hub list, FK `seller_id` |
| `products_place_id_idx (place_id) where place_id is not null` | FK `place_id`, "products at this place" |
| `products_currency_idx (currency)` | FK `currency` |
| `products_active_newest_idx (created_at desc, id desc) where is_active` | browse, sort newest |
| `products_active_price_idx (price_minor, id) where is_active` | browse, sort by price |
| `products_active_popularity_idx (popularity desc, id desc) where is_active` | `/store/home` featured, browse sort `rating` (it orders by `popularity`) |
| `products_kind_idx (kind, created_at desc, id desc) where is_active` | filter by kind |
| `products_category_idx (category, created_at desc, id desc) where is_active` | filter by category |
| `products_city_trgm_idx` GIN trigram `(city) where is_active` | city filter `city=ilike.<value>` (trigram GIN serves ILIKE) |
| `products_search_idx` GIN `(search_vector)` | full-text (`search_vector=fts(simple).pet:*`) |

Dropped in `20261120003020` (no query used them): `products_city_idx (lower(city))` (ILIKE cannot use
it), `products_active_rating_idx` (the rating sort orders by `popularity`), and the `search_text`
column with its trigram index `products_search_trgm_idx` (no RPC or filter read them).

Triggers: `products_validate` (before insert / update of the business columns: friendly 422 messages),
`products_set_updated_at`. RLS: everyone reads (including inactive, so old carts / orders render);
a Business seller inserts / updates their own listings; no client delete.

Computed field: `public.is_owned(products)` → `select=*,is_owned`.

## public.cart_items

Cart lines: physical goods and experiences only.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | `auth.uid()` | PK part, FK → `profiles(id)` **on delete cascade** |
| `product_id` | uuid | no | | PK part, FK → `products(id)` **on delete cascade** |
| `quantity` | integer | no | | `between 1 and 99` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: PK `(user_id, product_id)` (own cart, upsert target); `cart_items_product_id_idx (product_id)` (FK).
Triggers: `cart_items_validate` (rejects digital, inactive, over-stock and mixed-currency lines),
`cart_items_set_updated_at`. RLS: own rows, all four actions.

## public.orders

The buyer's order. `status` is the buyer-facing aggregate of the order's fulfillment slices. Server-owned:
clients can only read.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `buyer_id` | uuid | yes | | FK → `profiles(id)` **on delete set null** (history survives) |
| `status` | text | no | `'pendingPayment'` | `in ('pendingPayment','paid','shipped','delivered','cancelled','refunded')` |
| `subtotal_minor` | bigint | no | | `> 0` |
| `shipping_minor` | bigint | no | | `>= 0` |
| `total_minor` | bigint | no | | |
| `currency` | text | no | | FK → `store_currencies(code)` **on delete restrict** |
| `shipping_address` | jsonb | yes | | null or a JSON object (API `Address` snapshot) |
| `idempotency_key` | text | no | | 1–100 chars |
| `payment_provider` | text | no | | provider id at checkout time (`mock`, ...) |
| `payment_reference` | text | yes | | provider payment id, written once |
| `paid_at` | timestamptz | yes | | |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table constraints: `orders_total_is_sum check (total_minor = subtotal_minor + shipping_minor)`,
`orders_buyer_idempotency_key unique (buyer_id, idempotency_key)` (checkout replay),
`orders_payment_reference_key unique (payment_provider, payment_reference)` (webhook lookup).

Indexes:

| Index | Serves |
|---|---|
| `orders_buyer_feed_idx (buyer_id, created_at desc, id desc)` | `GET /me/orders`, FK `buyer_id`, RLS subqueries |
| `orders_pending_idx (created_at, id) where status = 'pendingPayment'` | expiry job (oldest unpaid first) |
| `orders_currency_idx (currency)` | FK `currency` |
| the two unique constraints above | idempotent checkout, payment lookup by reference |

Triggers: `orders_guard` (state machine, immutable money / keys, `buyer_id` may only become null,
`payment_reference` written once, sets `paid_at`), `orders_set_updated_at`.
RLS: buyer and admin read. Computed field: `public.refund_pending_minor(orders)`.

## public.order_items

Order lines, **snapshotted** at checkout (title, image, unit price), so later product edits never change history.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `order_id` | uuid | no | | FK → `orders(id)` **on delete restrict** |
| `product_id` | uuid | yes | | FK → `products(id)` **on delete set null** |
| `seller_id` | uuid | yes | | FK → `seller_profiles(id)` **on delete set null** |
| `kind` | text | no | | `in ('physical','experience')` (never digital) |
| `title` | text | no | | |
| `image_url` | text | yes | | first product image at checkout |
| `unit_price_minor` | bigint | no | | `> 0` |
| `quantity` | integer | no | | `> 0` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: `order_items_order_seller_idx (order_id, seller_id)` (lines of an order / of one seller's slice,
FK `order_id`); `order_items_product_id_idx (product_id) where product_id is not null`;
`order_items_seller_id_idx (seller_id) where seller_id is not null` (FK, seller RLS).

Triggers: `order_items_guard` (every column immutable, except the FK actions setting `product_id` /
`seller_id` to null), `order_items_set_updated_at`. RLS: the buyer of the order, the seller of the line, admins.

## public.order_fulfillments

The API's `SellerOrder`: one slice per (order, seller) with that seller's subtotal, status, tracking and refund.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `order_id` | uuid | no | | FK → `orders(id)` **on delete restrict** |
| `seller_id` | uuid | yes | | FK → `seller_profiles(id)` **on delete set null** |
| `status` | text | no | `'pendingPayment'` | `in ('pendingPayment','paid','shipped','delivered','cancelled')` |
| `subtotal_minor` | bigint | no | | `> 0` |
| `currency` | text | no | | FK → `store_currencies(code)` **on delete restrict** |
| `tracking_number` | text | yes | | ≤ 100 |
| `refund_status` | text | no | `'none'` | `in ('none','required','refunded')` |
| `refund_minor` | bigint | no | `0` | `>= 0` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Table constraints: `order_fulfillments_order_seller_key unique (order_id, seller_id)` and

```sql
constraint order_fulfillments_refund_consistency check (
  (refund_status = 'none' and refund_minor = 0)
  or (refund_status <> 'none' and status = 'cancelled' and refund_minor > 0))
```

Indexes:

| Index | Serves |
|---|---|
| unique `(order_id, seller_id)` | FK `order_id`, `lock_slice` lookup |
| `order_fulfillments_seller_feed_idx (seller_id, created_at desc, id desc)` | `seller_orders()` keyset, FK `seller_id` |
| `order_fulfillments_seller_status_idx (seller_id, status, created_at desc, id desc)` | `seller_orders(p_status)`, `seller_stats()` |
| `order_fulfillments_refund_required_idx (order_id) where refund_status = 'required'` | `refund_pending_minor`, pending refunds |
| `order_fulfillments_currency_idx (currency)` | FK `currency` |

Triggers: `order_fulfillments_guard` (slice state machine, refund state machine, amounts immutable),
`order_fulfillments_set_updated_at`. RLS: the seller of the slice, the buyer, admins.

## public.entitlements

Verified StoreKit 2 purchases of Dalil digital products. One row per `original_transaction_id`;
renewals update the row. Written only by the service role.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `user_id` | uuid | no | | FK → `profiles(id)` **on delete cascade** |
| `product_id` | uuid | no | | FK → `products(id)` **on delete restrict** |
| `app_store_product_id` | text | no | | |
| `original_transaction_id` | text | no | | unique |
| `transaction_id` | text | no | | newest transaction seen |
| `purchased_at` | timestamptz | no | | original purchase date |
| `latest_purchase_at` | timestamptz | no | | purchase date of the newest transaction (older ones never overwrite) |
| `expires_at` | timestamptz | yes | | subscriptions |
| `revoked_at` | timestamptz | yes | | refund / revoke |
| `environment` | text | no | | `in ('Production','Sandbox','Xcode','LocalTesting')` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `(original_transaction_id)` (upsert target); `entitlements_user_product_idx (user_id, product_id)`
(FK `user_id`, `is_owned()`); `entitlements_product_id_idx (product_id)` (FK).
Triggers: `entitlements_set_updated_at`. RLS: owner reads.

## public.active_entitlements (view)

`security_invoker = true`. Entitlements that are not revoked and not expired: `GET /me/entitlements`.

```sql
select e.id, e.user_id, e.product_id, e.app_store_product_id, e.original_transaction_id,
       e.purchased_at, e.expires_at, e.environment
from public.entitlements e
where e.revoked_at is null and (e.expires_at is null or e.expires_at > now());
```

Grants: select to `authenticated`, `service_role` (not `anon`). The `entitlements` policy limits rows to the caller.

---

## private.store_settings

A singleton: the active payment provider and the unpaid-order timeout. Not exposed over HTTP; the
Edge Functions read it through `public.store_config()`.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | boolean | no | `true` | PK, `check (id)`: only one row can exist |
| `payment_provider` | text | no | `'disabled'` | `in ('disabled','mock')` |
| `order_payment_timeout` | interval | no | `'30 minutes'` | `> interval '0'` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

The boolean-PK-with-check trick: the primary key can only be `true`, so a second row is impossible.
Triggers: `store_settings_set_updated_at`. RLS enabled, no policies, all privileges revoked from API roles.

## private.payment_events

Log of every payment webhook. `unique (provider, event_id)` makes redeliveries no-ops.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `provider` | text | no | | |
| `event_id` | text | no | | 1–255 chars |
| `type` | text | no | | |
| `order_id` | uuid | yes | | FK → `orders(id)` **on delete restrict** |
| `payload` | jsonb | no | | raw provider body |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `(provider, event_id)`; `payment_events_order_id_idx (order_id) where order_id is not null`.

## private.app_store_transactions

Every verified StoreKit transaction seen (from the app or from a notification). Kept after account deletion.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `transaction_id` | text | no | | unique |
| `original_transaction_id` | text | no | | |
| `user_id` | uuid | yes | | FK → `profiles(id)` **on delete set null** |
| `app_store_product_id` | text | no | | |
| `environment` | text | no | | |
| `purchase_date` | timestamptz | no | | |
| `expires_date` | timestamptz | yes | | |
| `revocation_date` | timestamptz | yes | | |
| `source` | text | no | | `in ('client','notification')` |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `(transaction_id)`; `(original_transaction_id)`; `(user_id) where user_id is not null`.

## private.app_store_notifications

App Store Server Notifications v2 log. `unique (notification_uuid)` makes Apple's retries no-ops.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `notification_uuid` | text | no | | unique |
| `notification_type` | text | no | | e.g. `REFUND`, `DID_RENEW` |
| `subtype` | text | yes | | |
| `original_transaction_id` | text | yes | | |
| `outcome` | text | no | `'received'` | set after processing: `ignored`, `unmatched`, `revoked`, `restored`, `unchanged`, `applied`, `unknown_product` |
| `payload` | jsonb | no | | decoded notification |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: unique `(notification_uuid)`; `(original_transaction_id) where original_transaction_id is not null`.

The three log tables have RLS enabled, no policies and no grants for API roles; only definer functions write them.

---

## public.bug_reports

Reports sent from Settings → Report a Bug.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `user_id` | uuid | no | `auth.uid()` | FK → `profiles(id)` **on delete cascade** (reports go with the account) |
| `category` | text | no | | `bug`, `crash`, `design`, `content`, `other` |
| `title` | text | no | | 3–120 characters, trimmed |
| `description` | text | no | | 10–2000 characters, trimmed |
| `app_version`, `os_version`, `device_model` | text | yes | | ≤ 40 / 40 / 60 characters; filled in by the app |
| `status` | text | no | `'open'` | `open`, `in_progress`, `resolved`, `closed`; only admins change it |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: `(status, created_at desc)` (triage), `(user_id, created_at desc)` (FK + daily limit).
Triggers: `bug_reports_before_insert` (trims text; more than 10 reports in 24 h raises `PT429`
`rate_limited`), `bug_reports_set_updated_at`. Grants: `authenticated` may select and insert
`category, title, description, app_version, os_version, device_model` only. RLS: insert own; select
own, or all for admins. No update or delete from the app.

## public.photo_challenge_completions

First Photo Challenge success per user and place (`20261204000200`). Written only by
`public.complete_photo_challenge()`.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | | PK part, FK → `profiles(id)` **on delete cascade** |
| `place_id` | uuid | no | | PK part, FK → `places(id)` **on delete cascade** |
| `completed_at` | timestamptz | no | `now()` | |

Indexes: PK `(user_id, place_id)` (once per place, FK `user_id`), `photo_challenge_completions_place_id_idx`
(FK `place_id`). Triggers: `photo_challenge_completions_grant_achievements` (after insert: grants
`photo-challenge-<slug>`, whose 50 XP is the reward, and `photo-challenge-all` at the third place).
Grants: `authenticated` select only. RLS: owner (or admin) reads.

## public.place_reviews

Star ratings with an optional short text (`20261204000300`). One per user and place.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `place_id` | uuid | no | | FK → `places(id)` **on delete cascade**; not updatable by clients |
| `user_id` | uuid | no | `auth.uid()` | FK → `profiles(id)` **on delete cascade**; not writable by clients |
| `rating` | smallint | no | | `between 1 and 5` |
| `text` | text | no | `''` | ≤ 500 characters, trimmed |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Constraints / indexes: `place_reviews_user_place_key unique (user_id, place_id)` (one review each, FK
`user_id`), `place_reviews_place_feed_idx (place_id, created_at desc, id desc)` (list keyset, FK `place_id`).
Triggers: `place_reviews_normalize` (trims text), `place_reviews_set_updated_at`, `place_reviews_sync_place`
(after insert / update / delete: recomputes the place's `rating` / `review_count`),
`place_reviews_grant_achievements` (after insert: `first-review`, `review-all-places`; a deleted review
keeps them). Grants: `authenticated` select, insert `(place_id, rating, text)`, update `(rating, text)`,
delete. RLS: every signed-in user reads; the author inserts / updates / deletes; admins delete any.

## public.place_reviews_feed (view)

`security_invoker` view: a review with its author's `UserSummary` (`id, place_id, author_id,
author_display_name, author_avatar_path, author_level, rating, text, created_at, updated_at`). The app lists
`place_reviews_feed?place_id=eq.<id>&order=created_at.desc,id.desc` with a keyset `or=(...)` filter and
reads the caller's own review with `author_id=eq.<uid>`. Granted to `authenticated` only (anon: 42501).

---

## AI chat tables

Migration `20261202001000_ai_chat_rag.sql` (see [../AI_PLAN.md](../AI_PLAN.md)). The app never writes
these tables: the `ai-chat` Edge Function writes through `ai_chat_start` / `ai_chat_finish`
([FUNCTIONS.md](FUNCTIONS.md#ai-chat-service-role)).

### public.knowledge_chunks

The RAG knowledge base, filled by `tools/rag/ingest.py`.

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `place_id` | uuid | yes | | FK → `places(id)` **on delete cascade**; null = general knowledge |
| `lang` | text | no | | `en`, `ar` |
| `source` | text | no | | 1–300 characters: `content/places/petra/en.md` or `places:petra` (the place row) |
| `heading` | text | no | `''` | ≤ 300 characters (the `##` section) |
| `chunk_index` | integer | no | `0` | ≥ 0 |
| `content` | text | no | | 1–12000 characters |
| `token_count` | integer | no | | > 0 |
| `content_hash` | text | no | | **unique**; sha256 hex of the embedded text + model (unchanged chunks are never re-embedded) |
| `embedding_model` | text | no | | e.g. `text-embedding-3-small` |
| `embedding` | `extensions.vector(1536)` | no | | |
| `created_at`, `updated_at` | timestamptz | no | `now()` | |

Indexes: HNSW `(embedding vector_cosine_ops)`, `(place_id, lang)`, `(source)`. RLS on, no policies, no
grants for `anon` / `authenticated`; service role only.

### public.ai_conversations

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `user_id` | uuid | no | | FK → `profiles(id)` **on delete cascade** |
| `place_id` | uuid | yes | | FK → `places(id)` on delete set null; the place the chat was opened from |
| `title` | text | no | `''` | ≤ 120 characters (the first question) |
| `created_at`, `updated_at` | timestamptz | no | `now()` | `ai_conversations_set_updated_at` |

Indexes: `(user_id, updated_at desc)`, `(place_id) where place_id is not null`. Grants: `authenticated`
select, delete. RLS: select and delete own.

### public.ai_messages

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `id` | uuid | no | `gen_random_uuid()` | PK |
| `conversation_id` | uuid | no | | FK → `ai_conversations(id)` **on delete cascade** |
| `role` | text | no | | `user`, `assistant` |
| `content` | text | no | | 1–8000 characters |
| `emotion` | text | yes | | `idle`, `happy`, `sad`, `thinking` (assistant replies) |
| `model` | text | yes | | chat model that wrote the reply |
| `input_tokens`, `output_tokens` | integer | no | `0` | ≥ 0 |
| `created_at` | timestamptz | no | `now()` | |

Index: `(conversation_id, created_at, id)`. Grants: `authenticated` select. RLS: select when the
conversation is the caller's. Append-only (no update policy or grant).

### public.ai_usage

| Column | Type | Null | Default | Constraint / note |
|---|---|---|---|---|
| `user_id` | uuid | no | | PK part; FK → `profiles(id)` **on delete cascade** |
| `day` | date | no | | PK part; the calendar day in **Asia/Amman** |
| `requests` | integer | no | `0` | ≥ 0; counted by `ai_chat_start` before the OpenAI call |
| `input_tokens`, `output_tokens` | bigint | no | `0` | ≥ 0; added by `ai_chat_finish` |
| `voice_chars` | integer | no | `0` | ≥ 0; characters spoken by `ai-voice`, counted (and capped) by `ai_voice_start` |
| `voice_output_tokens` | bigint | no | `0` | ≥ 0; audio tokens added by `ai_voice_finish` |
| `transcribe_seconds` | integer | no | `0` | ≥ 0; seconds of recorded questions (iPhone and watch) transcribed by `ai-transcribe`, counted (and capped) by `ai_transcribe_start` |
| `updated_at` | timestamptz | no | `now()` | |

Grants: `authenticated` select. RLS: select own. A request counts even if OpenAI then fails (accepted
for now).

---

## Storage buckets

Rows in Supabase's `storage.buckets` (migrations `20261120000600`, `20261120002020`, `20261201000200` and `20261202000300`; the first three are
also declared in `config.toml`):

| Bucket | Public read | Max size | MIME types | Who writes |
|---|---|---|---|---|
| `avatars` | yes | 10 MB | jpeg, png, heic | owner, under `<uid>/` |
| `post-images` | yes | 10 MB | jpeg, png, heic | owner, under `<uid>/` |
| `place-images` | yes | 10 MB | jpeg, png, heic | admins |
| `product-images` | yes | 10 MB | jpeg, png, heic | Business sellers / admins, under `<uid>/` |
| `ar-models` | yes | 25 MB | usdz (`model/vnd.usdz+zip`, octet-stream) | admins |
| `place-audio` | yes | 10 MB | `audio/mpeg` | admins; objects `<place slug>/narration.<en\|ar>.mp3` |

Tables store the object **path** (`<uid>/<file>`), never a URL; the exceptions are `ar_experiences.model_reference` (full public URL of an `ar-models` file, because the app's loader takes a URL) and `places.narration_url_en` / `narration_url_ar` (full public URL of a `place-audio` file, because AVPlayer streams from a URL). Policies: [AUTH_AND_RLS.md](AUTH_AND_RLS.md#storage).
