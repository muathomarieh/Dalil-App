# Migrations

All files are in `supabase/migrations/`, applied in file-name order. Each one is a single transaction
(`begin; ... commit;`) and uses `if not exists` / `create or replace` / `drop ... if exists` where cheap,
so re-running a file on a database that already has it does not fail.

Numbering: `20261120000100`–`000700` core (API §1–§6), `001000`–`001110` Store (§7), `002000`+ fixes that
span both, `20261201…`+ later features. 32 files in total.

## In order

### 20261120000100_extensions_and_schemas.sql

- Creates schema `extensions` and installs `pgcrypto` and `pg_trgm` there.
- Creates schema `private`: revokes everything from `public`, grants `usage` to `anon`, `authenticated`,
  `service_role` (policies and generated columns call a few helpers), and revokes default `execute` on
  future functions.
- Functions: `private.set_updated_at()`, `array_text`, `search_terms`, `prefix_tsquery`, `search_phrase`.

Depends on: nothing (on hosted Supabase the `auth` / `storage` schemas already exist).

### 20261120000200_profiles_and_roles.sql

- Tables `profiles` (generated `level` / `next_level_xp`, role / type check) and `user_settings`.
- Triggers `profiles_normalize`, `profiles_set_updated_at`, `user_settings_set_updated_at`.
- `private.current_user_role()`, `private.is_admin()` (definer).
- `private.handle_new_user()` + trigger `on_auth_user_created` on `auth.users`.
- Column grants (`role` hidden, 3 writable columns) and the profile / settings policies.

Depends on: 000100 (`private`, `set_updated_at`), `auth.users`.

### 20261120000300_places.sql

- Tables `places` (generated `popularity`, `search_vector`, `search_text`; lat/lng checks) and
  `ar_experiences` (one per place).
- Six indexes on places, `set_updated_at` triggers, public-read / admin-write policies.

Depends on: 000100 (trigram ops, `set_updated_at`), 000200 (`is_admin`).

### 20261120000400_achievements_and_xp.sql

- Tables `achievements`, `user_achievements` (XP snapshot column).
- `private.award_xp`, the two XP triggers, `private.grant_achievement`.
- Policies: catalog public; earned rows owner / admin read, admin write.

Depends on: 000200 (`profiles`, `is_admin`).

### 20261120000500_posts.sql

- Tables `posts` (generated search columns, text-or-image check), `post_likes`.
- `private.normalize_post` trigger, `post_likes_maintain_count` trigger, `post_likes_in_window`.
- Six post indexes, one like index, grants and policies.
- View `public.posts_feed` (security_invoker).

Depends on: 000100 (`array_text`), 000200, 000300 (`places`).

### 20261120000600_storage.sql

- Buckets `avatars`, `post-images`, `place-images` (public, 10 MB, jpeg / png / heic), upserted by id.
- Seven policies on `storage.objects` (owner folder for user buckets, admin for place images).

Depends on: 000200 (`is_admin`), `storage` schema.

### 20261120000700_rpc.sql

- `public.search_places`, `public.list_posts`, `public.like_post`, `public.unlike_post`,
  `public.set_user_type`, `public.delete_my_account` and their grants.

Depends on: 000100–000500.

### 20261120001000_store_settings_and_helpers.sql

- `private.store_settings` singleton (provider `disabled`, 30 min timeout) and its row.
- `public.store_currencies` with JOD / USD / EUR rows.
- `private.raise_api`, `private.iso`, `private.payment_provider`, `private.normalize_address`,
  `public.store_config()`.

Depends on: 000100.

### 20261120001010_store_seller_profiles.sql

- `seller_profiles` (generated `popularity`), normalise trigger, Business-only insert / update policies.

Depends on: 000200 (`profiles`, `current_user_role`), 001000 (`raise_api`).

### 20261120001020_store_products.sql

- `products` with the four App Store compliance checks, 13 indexes, `validate_product` trigger,
  computed field `public.product_count(seller_profiles)`, seller-own policies.

Depends on: 000300 (`places`), 001000 (`store_currencies`), 001010.

### 20261120001030_store_cart.sql

- `cart_items`, `validate_cart_item` trigger, own-rows policies.

Depends on: 001020.

### 20261120001040_store_orders.sql

- `slice_transition_allowed`, `order_transition_allowed`.
- Tables `orders`, `order_items`, `order_fulfillments`; guard triggers; read helpers
  `refund_pending_minor` (computed field), `order_item_json`, `order_json`, `seller_order_json`; read-only policies.

Depends on: 001000–001020.

### 20261120001050_store_order_transitions.sql

- Internal transition functions: `lock_order`, `lock_slice`, `restore_stock`, `aggregate_order_status`,
  `reaggregate_order`, `cancel_locked_unpaid`, `mark_order_paid`, `cancel_unpaid_order`,
  `slice_shipping_share`, `cancel_locked_paid_slice`, `update_slice`, `cancel_paid_slice`,
  `mark_slice_refunded`, `settle_inline_refund`. No grants (owner only).

Depends on: 001040.

### 20261120001060_store_checkout.sql

- `private.checkout`, `private.checkout_result`, `public.checkout`, `public.my_order`.

Depends on: 001000 (`payment_provider`, `normalize_address`), 001030 (`cart_items`), 001040 (`order_json`).

### 20261120001070_store_seller_rpcs.sql

- `private.require_seller`, `public.seller_orders`, `public.seller_update_order`, `public.seller_stats`.

Depends on: 001040, 001050.

### 20261120001080_store_payments.sql

- `private.payment_events` webhook log.
- Service-role RPCs `store_record_payment_reference`, `store_mark_order_paid`, `store_cancel_unpaid_order`,
  `store_apply_payment_event`, `store_pending_refunds`, `store_mark_slice_refunded`.

Depends on: 001040, 001050.

### 20261120001090_store_entitlements.sql

- `entitlements`, view `active_entitlements`, computed field `is_owned(products)`.
- Logs `private.app_store_transactions`, `private.app_store_notifications`.
- `active_entitlements_json`, `log_app_store_transaction`, `upsert_entitlement`,
  `store_grant_apple_entitlement`, `store_apply_app_store_notification`.

Depends on: 001020, 000200.

### 20261120001100_store_pending_order_expiry.sql

- `private.expire_pending_orders`, `public.store_expire_pending_orders` (service role).
- After `commit`: a guarded `do` block that, if pg_cron is available **and** preloaded, creates the
  extension and schedules `dalil-expire-pending-orders` every minute. Otherwise (and on any error) it only
  raises a notice, so the migration never fails because of pg_cron. Known flaw: reading
  `shared_preload_libraries` needs superuser / `pg_read_all_settings`, so as the `postgres` migration
  role it can fail into the notice. `20261120003030` fixes the scheduling.

Depends on: 001050.

### 20261120001110_store_account_deletion.sql

- `private.store_before_profile_delete()` + trigger `profiles_store_before_delete` (before delete on `profiles`).

Depends on: 001050.

### 20261120002000_reference_data.sql

Production reference rows (hosted Supabase never runs `supabase/seeds`):

- the 12 achievements (one per attraction, common, 100 XP), upserted by `slug` (`dead-sea` is replaced by `desert-castles` in `20261202000100`);
- the 6-product App Store catalog (fixed ids, App Store ids, JOD display prices), upserted by
  `app_store_product_id`, never clearing a `place_id` a content load attached.

Depends on: 000400, 001020 (and 000300 for the optional place lookup).

### 20261120002010_delete_account_via_function.sql

- Revokes `public.delete_my_account()` from `anon` / `authenticated` (calling it directly left Storage
  files behind) and comments it as deprecated. Clients use the `delete-account` Edge Function.

Depends on: 000700.

### 20261120002020_product_images_bucket.sql

- Bucket `product-images` (public, 10 MB, jpeg / png / heic), upserted by id, for seller logos, covers and
  listing photos. Paths are `<uid>/<file>`, stored in `seller_profiles` / `products`.
- Four policies on `storage.objects`: the owner reads / deletes under their own folder; insert and update
  additionally require app role `business` or `admin`.
- Also declared in `config.toml` (`[storage.buckets.product-images]`, same limits) like the three core
  buckets; the migration is what creates it on hosted projects.

Depends on: 000200 (`current_user_role`), 000600 (same pattern).

### 20261120003000_review_functions.sql

Review fixes ([REVIEW.md](REVIEW.md)):

- `private.checkout` locks the buyer's profile `for update` (was `for share`), so a concurrent cart
  insert waits instead of entering the order unvalidated.
- `private.store_before_profile_delete` also cancels other buyers' unpaid orders that contain a slice
  of the deleted seller.
- `private.order_json` reuses `public.refund_pending_minor(o)`.
- Drops `public.delete_my_account()` (unreachable since 002010).
- Revokes `slice_transition_allowed` / `order_transition_allowed` from `authenticated`.

Depends on: 001060, 001110, 001040, 002010.

### 20261120003010_review_storage_policy_consolidation.sql

- Replaces the eleven per-bucket `storage.objects` policies with one permissive policy per action
  (`dalil buckets: select own / insert / update / delete`). Same rules.

Depends on: 000600, 002020.

### 20261120003020_review_indexes.sql

- Drops unused `products_city_idx` (replaced by trigram `products_city_trgm_idx`, which serves the app's
  `city=ilike` filter), `products_active_rating_idx`, `places_lat_lng_idx`, and the unused
  `products.search_text` column with `products_search_trgm_idx`.

Depends on: 000300, 001020.

### 20261120003030_review_pg_cron_schedule.sql

- On Supabase (role `supabase_admin` exists): `create extension if not exists pg_cron with schema
  pg_catalog` and `cron.schedule('dalil-expire-pending-orders', ...)` (updates the job if it exists);
  errors abort the migration. Elsewhere: a notice only.

Depends on: 001100.

### 20261201000100_bug_reports.sql

`public.bug_reports` with its checks, two indexes, the trim + daily-limit trigger
(`private.bug_reports_before_insert`, 10 per user per 24 h), column grants and RLS (insert own, read own
or admin). Tests: `supabase/tests/bug_reports_test.sql`.

Depends on: 000100 (`private.set_updated_at`), 000200 (`profiles`, `private.is_admin`).

### 20261201000200_ar_models_bucket.sql

Bucket `ar-models` (public, 25 MB, usdz MIME types) for the `.usdz` files behind `ar_experiences` rows
with `model_kind = 'remote'`. Recreates the three `dalil buckets` write policies from 003010 with
`ar-models` added next to `place-images` (admins write). Tests: `supabase/tests/storage_test.sql`.

Depends on: 000600 / 003010 (storage policies), 000200 (`private.is_admin`).

### 20261202000100_desert_castles_achievement.sql

The app now covers three places (Petra, Qusayr Amra, Qasr Kharana). Deletes achievement `dead-sea`
("Visit Dead Sea") and upserts `desert-castles` ("Desert Castles", common, 100 XP). Grants of
`dead-sea` cascade away and the `user_achievements` XP trigger takes back their XP. Idempotent.

Depends on: 002000 (achievement catalog), the XP trigger on `user_achievements`.

### 20261202000200_place_arabic_content.sql

Nullable Arabic columns: `places.name_ar` (1–200 chars), `subtitle_ar`, `description_ar`,
`address_ar`, `city_ar`, `key_facts_ar`; `ar_experiences.title_ar`, `subtitle_ar`. The app shows the
Arabic value when its language is Arabic and falls back to English when it is null or blank.
`places.search_vector` and `search_text` are redefined (`ALTER COLUMN … SET EXPRESSION`, **Postgres
17+**; one table rewrite, GIN indexes rebuilt) to include the Arabic name, subtitle and description
with Arabic diacritics and tatweel stripped, so `search_places` matches Arabic by prefix and infix.
Tests: `supabase/tests/core_rls_test.sql`.

Depends on: 000300 (`places`, `ar_experiences`).

### 20261202000300_place_audio.sql

Bucket `place-audio` (public, 10 MB, `audio/mpeg`; objects `<slug>/narration.<en|ar>.mp3`) and the
three `dalil buckets` write policies recreated with `place-audio` added to the admin-only list.
`places.narration_url_en` / `narration_url_ar`: full public URLs (`~ '^https?://'`), null = none.
Tests: `supabase/tests/core_rls_test.sql` (admin can upload, traveler cannot; URL check).

Depends on: 20261201000200 (current storage policies), 000200 (`private.is_admin`).

### 20261202001000_ai_chat_rag.sql

AI chat with RAG ([../AI_PLAN.md](../AI_PLAN.md)): `create extension vector with schema extensions`
(pgvector); `knowledge_chunks` (1536-dim embeddings, HNSW cosine index, unique content hash, service role
only); `match_knowledge_chunks`; `ai_conversations`, `ai_messages`, `ai_usage` with owner-read RLS
(owners may delete conversations); `ai_chat_start` (daily cap per Asia/Amman day, PT429 `rate_limited`)
and `ai_chat_finish`, both service role only. Tests: `supabase/tests/ai_chat_test.sql` (needs pgvector
locally: `brew install pgvector`).

Depends on: 000100 (`private.set_updated_at`), 000200 (`profiles`), 000300 (`places`).

### 20261204000100_more_achievements.sql

Nine achievements upserted by slug: `photo-challenge-petra` / `-qusayr-amra` / `-qasr-kharana` (50 XP),
`photo-challenge-all` (150), `first-review` (50), `review-all-places` (150), `first-ar` (50),
`first-question` (50), `level-5` (100); `image_url` stays `''` (the app draws a rarity-coloured rosette).
`private.grant_achievement_by_slug`; triggers `ai_messages_grant_first_question` and
`profiles_grant_level_achievements`; backfills both for existing users. `first-ar` has no automatic grant
(no server-side event). Tests: `supabase/tests/gamification_test.sql`.

Depends on: 000400 (`grant_achievement`, XP triggers), 20261202001000 (`ai_messages`).

### 20261204000200_photo_challenge.sql

`photo_challenge_completions` (PK user + place, owner read, no client writes), its after-insert trigger
granting `photo-challenge-<slug>` (the 50 XP reward) and `photo-challenge-all`, and the definer RPC
`public.complete_photo_challenge(p_place_id)` for `authenticated`. Recognition is client-asserted
([FUNCTIONS.md](FUNCTIONS.md#photo-challenge-and-reviews)).

Depends on: 20261204000100 (catalog, `grant_achievement_by_slug`), 000300 (`places`).

### 20261204000300_place_reviews.sql

`place_reviews` (1–5 stars, text ≤ 500, unique per user + place, author writes, signed-in read), view
`place_reviews_feed`, triggers that make `places.rating` / `review_count` derived
(`places_derive_rating`, `place_reviews_sync_place`) and grant `first-review` / `review-all-places`.
The final `update places set rating = rating` replaces every hand-written rating with the real aggregate
(on the live project Petra's 4.8 / 12000 becomes 0 / 0 until people review it). The seed adds one review of
Petra by `business@dalil.dev`, so trending still has Petra first locally.

Depends on: 20261204000100, 000300 (`places`, generated `popularity`), 000200 (`profiles`).

### 20261204000900_rename_bundled_images.sql

Data only. The iOS asset catalog renamed its photos to what they show, so stored names are rewritten in
`places.images`, `products.image_urls` and `seller_profiles.logo_url` / `cover_url`: `petra5` →
`petra-monastery-above`, `petra6` → `petra-treasury-camels`, `gate_for_petra` →
`petra-monastery-cave-frame`, `siq` / `Siq` → `dalil-compass-mark`, `DeadSea` → `art:sea:water.waves`
(seller logo: `art:sea:drop.fill`). `order_items.image_url` snapshots are left alone. Idempotent.

Depends on: 000300 (`places`), 001010 (`seller_profiles`), 001020 (`products`), 002000 (the rows it renames).

### 20261204001000_remove_old_place_achievements.sql

Data only. Deletes the visit achievements for sites the app no longer covers (`jerash`, `wadi-rum`, `aqaba`,
`amman-citadel`, `mount-nebo`, `madaba`, `dana-biosphere-reserve`, `ajloun-castle`, `umm-qais`,
`kerak-castle`); `petra` and `desert-castles` stay. Cascades to `user_achievements` (XP debited by the
trigger; none had been earned live). Idempotent.

Depends on: 002000 (the rows it deletes).

### 20261204001100_record_ar_view.sql

Definer RPC `public.record_ar_view(p_experience_id)` for `authenticated`: grants `first-ar` (50 XP) once for
`auth.uid()`; called by the app when an AR experience's model has loaded. Client-asserted like the Photo
Challenge. PT401 without a session, PT404 for an unknown experience. Tests: `gamification_test.sql`.

Depends on: 20261204000100 (`first-ar`, `grant_achievement_by_slug`).

### 20261208000100_ai_voice.sql

The voice guide ([../AI_PLAN.md](../AI_PLAN.md) §11): `ai_usage.voice_chars` and
`ai_usage.voice_output_tokens`; `ai_voice_start` (daily character allowance per Asia/Amman day, PT429
`rate_limited`, counted before any OpenAI call) and `ai_voice_finish` (adds the audio tokens), both
service role only. Tests: `supabase/tests/ai_voice_test.sql`.

Depends on: 20261202001000 (`ai_usage`).

### 20261215000100_ai_transcribe.sql

Listening for the Apple Watch ([../AI_PLAN.md](../AI_PLAN.md) §12): `ai_usage.transcribe_seconds` and
`ai_transcribe_start` (daily allowance of recorded seconds per Asia/Amman day, PT429 `rate_limited`,
counted before any OpenAI call), service role only. Tests: `supabase/tests/ai_transcribe_test.sql`.

Depends on: 20261202001000 (`ai_usage`).

## Content loads (not migrations)

`supabase/content/*.sql` are one-off, idempotent content scripts for the **live** project, run by
hand in the SQL editor as postgres after the migrations they need.

| File | Contents |
|---|---|
| `20261202_focus_three_places.sql` | (Its `rating` / `review_count` values are ignored since `20261204000300`: the trigger derives them from reviews.) Deletes places `siq` and `dead-sea` (posts / products keep their rows with `place_id` null; AR rows cascade), upserts Petra, Qusayr Amra and Qasr Kharana with English + Arabic text and their AR experiences, sets `narration_url_*` only for MP3s present in `place-audio`, and aborts unless exactly those three places remain. Re-run after uploading narration audio. Facts: `content/SOURCES.md`. |
| `20261204_place_images.sql` | Sets `images` of the three places to `place-images` bucket paths (`<slug>/<name>.jpg`, first = hero; files and licences in `art/place-images/`). Aborts unless every object exists in `storage.objects` and the three places exist. Run after uploading the photos. |
| `20261228_six_new_places.sql` | Adds one place per category (Jordan Museum, Wadi Rum, King Abdullah I Mosque, Royal Automobile Museum, Hashem Restaurant, Souk Jara) with English + Arabic text, photos and AR experiences; leaves the first three alone. Aborts unless every photo and model is in storage; sets `narration_url_*` only for MP3s present in `place-audio`. Needs app build 17 (photo credits, seasonal hours). |

## Seeds (not migrations)

`supabase/seeds/*.sql` run only on a local stack (`[db.seed]` in `config.toml`) or by hand. They are
idempotent (upserts / `where not exists`).

| File | Contents | Production? |
|---|---|---|
| `01_core.sql` | 9 places with Arabic text (same rows as `content/20261202_focus_three_places.sql` and `content/20261228_six_new_places.sql`), 9 AR experiences (remote models from the hosted `ar-models` bucket), demo users `traveler@` / `business@dalil.dev` (password `DalilDemo123!` on real Supabase only), 2 achievements + 1 post for the traveler, 1 review of Petra by the business user | **No** as a whole (demo users). The places / AR sections are a template for a content load |
| `02_store.sql` | Section 1: link `com.dalil.ar.petra.premium` to place `petra`. Section 2: provider → `mock`, 3 more Business users, 4 sellers, 16 listings | Section 1 only, after places exist |

## Forward-only workflow for changes

Migrations already applied anywhere are **never edited**. Postgres records which files ran
(`supabase_migrations.schema_migrations` on Supabase); an edited file would not run again, and the
databases would drift. Fix or extend with a new file.

1. Create the file: `supabase migration new add_reviews` → `supabase/migrations/<timestamp>_add_reviews.sql`
   (or create it by hand with a timestamp later than the last file).
2. Write it like the existing ones: `begin; ... commit;`, `if not exists`, table + indexes + RLS +
   grants in the same file, `set search_path = ''` on every function, explicit `on delete`.
3. Changing a constraint, e.g. allowing a new payment provider:

```sql
begin;
alter table private.store_settings drop constraint store_settings_payment_provider_check;
alter table private.store_settings add constraint store_settings_payment_provider_check
  check (payment_provider in ('disabled', 'mock', 'tap'));
commit;
```

4. Changing a function: `create or replace function` in the new migration with the same signature
   (re-state its `revoke` / `grant` lines). A different signature is a new function; drop the old one
   explicitly if nothing uses it.
5. Changing reference data: a new migration with the same upsert, never an edit of `20261120002000`.
6. Verify locally (shim path or `supabase db reset`), run both test files, then `supabase db push`
   against staging, then production.
7. Update these docs and the iOS DTOs / mappers if the API shape changed.
