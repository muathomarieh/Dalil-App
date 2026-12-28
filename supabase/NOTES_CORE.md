# Supabase port: core (non-Store) notes

These are working notes for the docs agent. The final docs go in `docs/database/`. Scope is API.md §1–§6.
The Store (§7) lives in migrations `20261120001000+`.

## Files

| File | What it does |
|---|---|
| `supabase/config.toml` | `project_id = "dalil"`. Email auth with confirmations on. Apple and Google enabled through `env()` secrets, `skip_nonce_check = false`. JWT expiry is 900 s and refresh tokens rotate. Declares the buckets `avatars`, `post-images` and `place-images`. Seeds come from `./seeds/*.sql`. |
| `migrations/20261120000100_extensions_and_schemas.sql` | Puts `pgcrypto` and `pg_trgm` in `extensions`. Creates the `private` schema (not exposed by the API), `private.set_updated_at()` and the search helpers. |
| `migrations/20261120000200_profiles_and_roles.sql` | Creates `profiles` and `user_settings`, the sign-up trigger on `auth.users`, `private.current_user_role()` and `private.is_admin()`, plus the column grants and RLS. |
| `migrations/20261120000300_places.sql` | Creates `places` and `ar_experiences`. Anyone can read them; only admins can write. |
| `migrations/20261120000400_achievements_and_xp.sql` | Creates `achievements` and `user_achievements`, and the XP triggers and functions. |
| `migrations/20261120000500_posts.sql` | Creates `posts`, `post_likes`, the likes-counter trigger, the normalisation trigger and the `posts_feed` view. |
| `migrations/20261120000600_storage.sql` | Creates the buckets and the `storage.objects` policies. |
| `migrations/20261120000700_rpc.sql` | Public RPCs: `search_places`, `list_posts`, `like_post`, `unlike_post`, `set_user_type`, `delete_my_account`. |
| `migrations/20261120002000_reference_data.sql` | Reference data that production needs: the 12 achievements (and the Store's 6-product catalog). |
| `migrations/20261120002010_delete_account_via_function.sql` | Revokes `delete_my_account()` from `anon` / `authenticated`. |
| `migrations/20261202000100_desert_castles_achievement.sql` | Replaces achievement `dead-sea` with `desert-castles` (the app covers Petra and the two castles only). |
| `migrations/20261202000200_place_arabic_content.sql` | Nullable Arabic columns (`places.*_ar`, `ar_experiences.title_ar` / `subtitle_ar`); search columns include the Arabic text, diacritics stripped. Needs Postgres 17+. |
| `migrations/20261202000300_place_audio.sql` | Bucket `place-audio` (admin-write MP3s) and `places.narration_url_en` / `narration_url_ar`. |
| `content/20261202_focus_three_places.sql` | One-off live content load: deletes `siq` / `dead-sea`, upserts the three places in English + Arabic, sets narration URLs for uploaded MP3s. |
| `content/20261228_six_new_places.sql` | One-off live content load: adds one place for each other category (six), with their AR experiences. |
| `seeds/01_core.sql` | The 9 places with Arabic text and their AR experiences (content), 2 demo users, the traveler's 2 achievements and 1 post. |
| `tests/core_rls_test.sql` | 122 plain-SQL assertions, run in one transaction and rolled back. |

## Tables (public, RLS enabled on all)

| Table | Purpose |
|---|---|
| `profiles` | One row per `auth.users` row (`on delete cascade`). Holds API `User` / `UserSummary` / `UserStats`, `user_type` (`Traveler` \| `Business`) and `role` (`traveler` \| `business` \| `admin`). `level` and `next_level_xp` are generated from `current_xp`. |
| `user_settings` | API `UserSettings`, visible to the owner only. Created by the sign-up trigger. |
| `places` | Points of interest, with optional Arabic `*_ar` columns and `narration_url_en` / `_ar`. Generated columns: `popularity` (rating × reviewCount), `search_vector` (tsvector, `simple` config) and `search_text` (for trigram search), both covering English and Arabic text. Lat/lng are double precision with range checks and a btree index; no PostGIS. |
| `ar_experiences` | At most one per place (`unique place_id`). `model_kind` + `model_reference` map to `ARModelSource`. |
| `achievements` | Achievement catalog, publicly readable. |
| `user_achievements` | Achievements a user has earned (PK `user_id, achievement_id`), plus `xp_awarded` as a snapshot. Only the owner can read their rows. Only the server or an admin writes them. |
| `posts` | Community posts. `author_id` defaults to `auth.uid()`. `image_paths` holds storage paths. `likes_count` is set by the trigger only. |
| `post_likes` | PK `(user_id, post_id)`. Only the liker can see their likes. Index `(post_id, created_at)` serves both the FK and trending. |
| view `posts_feed` | `security_invoker`. API `Post` rows: author summary, `place_name`, `liked_by_me`. |

## Functions

| Function | Security | Callable by |
|---|---|---|
| `private.set_updated_at()` trigger | invoker | triggers |
| `private.current_user_role() returns text` | definer, stable | anon, authenticated, service_role |
| `private.is_admin() returns boolean` | definer, stable | anon, authenticated, service_role |
| `private.handle_new_user()` trigger on `auth.users` | definer | trigger |
| `private.normalize_profile()` / `private.normalize_post()` triggers | invoker | triggers |
| `private.award_xp(p_user_id uuid, p_amount int) returns int` | definer | service_role |
| `private.grant_achievement(p_user_id uuid, p_achievement_id uuid) returns boolean` (idempotent) | definer | service_role |
| `private.user_achievements_snapshot_xp()` / `private.user_achievements_apply_xp()` triggers | definer | triggers |
| `private.post_likes_maintain_count()` trigger | definer | trigger |
| `private.post_likes_in_window(uuid, timestamptz, timestamptz) returns int` | definer, stable | anon, authenticated |
| `private.array_text(text[])`, `private.search_terms(text)`, `private.prefix_tsquery(text)`, `private.search_phrase(text)` | invoker, immutable | anon, authenticated |
| `public.search_places(p_q, p_category, p_limit, p_cursor_created_at, p_cursor_id) returns setof places` | invoker | anon, authenticated |
| `public.list_posts(p_category, p_place_id, p_author_id, p_q, p_sort, p_limit, p_cursor_created_at, p_cursor_id, p_cursor_score, p_window_end) returns table(...)` | invoker | anon, authenticated |
| `public.like_post(p_post_id) / public.unlike_post(p_post_id) returns table(likes_count, liked_by_me)` | invoker | authenticated |
| `public.set_user_type(p_user_type text) returns text` | definer | authenticated |
| ~~`public.delete_my_account() returns void`~~ | | dropped in `20261120003000` (clients use the `delete-account` function) |

Every function sets `search_path = ''` and uses fully-qualified names.

## How each endpoint maps to Supabase

| API.md | Supabase |
|---|---|
| `POST /auth/*` | Supabase Auth. `signUp` with `options.data = { displayName, userType }`; `signInWithPassword`; `signInWithIdToken` for Apple and Google; `refreshSession`; `signOut`. |
| `GET /me` | `profiles?id=eq.<uid>&select=<explicit columns>` plus `user_settings`. The email comes from the auth session. |
| `PATCH /me` | `update profiles (display_name, bio, avatar_path)` and `update user_settings (...)`. These are the only columns users can write. |
| `DELETE /me` | `POST /functions/v1/delete-account` → 204 (Storage files, then `auth.admin.deleteUser`). |
| `GET /users/:id` | `profiles?id=eq.x&select=id,display_name,avatar_path,level` |
| `GET /me/achievements` | `user_achievements?select=earned_at,achievements(*)&order=earned_at.desc,achievement_id.desc` |
| `GET /places` | `rpc/search_places`, or plain REST `places?order=created_at.desc,id.desc` |
| `GET /places/trending` | `places?order=popularity.desc,id.desc&limit=10` |
| `GET /places/:id`, `/ar-experience` | `places?id=eq.x`, `ar_experiences?place_id=eq.x` |
| `GET /posts` | `rpc/list_posts` |
| `GET /posts/:id` | `posts_feed?id=eq.x` |
| `POST`, `PATCH`, `DELETE /posts` | REST on `posts`. Column grants limit inserts to title, text, hashtags, category, place_id, location and image_paths, and updates to title, text, hashtags, category and location. |
| `PUT`/`DELETE /posts/:id/like` | `rpc/like_post`, `rpc/unlike_post` |
| `GET /achievements` | `achievements?order=xp_reward.asc,title.asc` |
| `POST /uploads` | Storage upload to `<bucket>/<uid>/<file>`. Paths are stored, not URLs. |

## Business rules reproduced in SQL

- Hashtags are normalised by a trigger: trimmed, leading `#` removed, empties dropped, case-insensitive duplicates removed (first spelling kept). Max 10 tags of 50 characters each.
- Posts: text up to 500 characters, at most 4 images, and text or an image is required. Title and location are trimmed, and empty values become null. Image paths must sit under the author's own folder.
- `likes_count` is maintained by a trigger and cannot be written by clients.
- `updated_at` changes only when content is edited, not when likes change.
- Levelling: `level = max(1, xp / 100)` and `next_level_xp = (level + 1) × 100`. This matches the server's `(level + 1) × 100`.
- XP: granting an achievement credits `xp_reward` once (the value is snapshotted). Revoking it debits that same amount.
- Search is a prefix full-text match (`simple` config, every term must match, punctuation and `#` ignored). It also matches the whole phrase as a trigram infix (`search_text like '%…%'` with a GIN `gin_trgm_ops` index). This is a deliberate superset for Arabic, where the attached article "ال" defeats prefix matching.
- Keyset pagination uses `(created_at desc, id desc)`. Trending uses `(score, created_at, id)` with the 7-day window frozen through `p_window_end`. A cursor used with the wrong sort returns 22023 (400).
- `display_name` is trimmed and 1–50 characters; `bio` is up to 300.

## Fixed seed UUIDs

- Demo users:
  - `traveler@dalil.dev` = `a0000000-0000-4000-8000-000000000001` (Traveler, 200 XP from 2 achievements, level 2)
  - `business@dalil.dev` = `a0000000-0000-4000-8000-000000000002` (Business). The Store seed attaches seller profile `db43f9ba-d2de-414a-9006-611fe001458a` to this user.
- Places:
  - petra `7782cc42-6029-4891-99a4-ae9b14eebc34`
  - qusayr-amra `ef8ae5dd-5374-43b6-b242-c1975885bc26`
  - qasr-kharana `0d2e1e37-39cb-4b01-b327-4eff3351f2a1`
  - (removed 2026-12-02: siq `76211455-2af2-49f2-9746-a182d3b15831`, dead-sea `0e721471-a968-46b2-a4fc-07147a85dc40`)
- AR experiences: petra-treasury `68b12c1a-98d0-43bc-b3de-f81bf53c0cca`, qusayr-amra
  `be83aac6-69fb-40ee-bd5c-83ab0d3cfad2`, qasr-kharana `a319426c-eff5-46e7-86a2-fc5f0712ab7c`
- Seed post: `b0000000-0000-4000-8000-000000000001`
- Achievements are keyed by slug (`petra`, `desert-castles`, `jerash`, …), with random ids, as on the server. The traveler holds `petra` and `desert-castles`.
- Password `DalilDemo123!` is set with bcrypt only when `auth.users.encrypted_password` exists, so on real Supabase but not on the local shim. On real Supabase the seed also adds an `auth.identities` email row.

## Not reproducible in pure SQL (needs an Edge Function or a client change)

1. **Full account deletion** (closed, see "Gaps closed"). `rpc/delete_my_account` deletes the auth user and everything that cascades from it, but not storage files. Supabase blocks direct deletes on `storage.objects`. A `delete-account` Edge Function (service role) should remove `avatars/<uid>/*` and `post-images/<uid>/*` through the Storage API, then call `auth.admin.deleteUser`. The Store's order settlement must run as a `BEFORE DELETE` trigger on `public.profiles`, which fires inside the same cascade.
2. **Upload ticket shape** (`{uploadURL, method, headers, publicURL}`). Replaced by direct Storage uploads. Content sniffing of the bytes is not possible in SQL; buckets restrict MIME type and limit files to 10 MB.
3. **Opaque cursors.** The RPCs take explicit keyset values. The app (or an Edge Function) encodes them as base64 to keep the wire contract's `nextCursor`.
4. **Wire shape.** Output is snake_case rows; paths are returned instead of URLs. The app builds `publicURL` from `avatar_path` / `image_paths` and maps rows to camelCase DTOs. The `{error, code, reason}` envelope comes from PostgREST errors (SQLSTATE mapping is in the header of `20261120000700_rpc.sql`).
5. **Auth specifics.** Supabase uses its own JWT claims, so there is no custom `role` claim (the optional fix is a custom access-token hook). The "claim an unverified account" flow is GoTrue's identity linking. With email confirmations on, unconfirmed password accounts cannot sign in. Check how linking behaves in the dashboard.
6. **`userType` on Apple/Google first sign-in.** `signInWithIdToken` cannot carry metadata, so the app calls `rpc/set_user_type` once after the first social sign-in. It is allowed only while `user_type_chosen_at` is null.
7. **Unknown `placeId` on POST /posts** returns FK error 23503 instead of a 422 message.

## Notes for the clients

- Never use `select=*` on `profiles`. The `role` column is not granted, so ask for columns explicitly. `posts_feed` and the other tables accept `*`.
- Read the caller's role with `private.current_user_role()`. It is SQL-only, used by policies; the app gets `user_type` from the profile.

## Manual steps for the owner

- Set `SUPABASE_AUTH_EXTERNAL_APPLE_CLIENT_ID` to `com.eightbitbiss.Dalil`, and `SUPABASE_AUTH_EXTERNAL_APPLE_SECRET` (only needed for the web flow). Also set `SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID` (the iOS client id), `SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET` and `SUPABASE_AUTH_SITE_URL`. On a hosted project, configure the same values in Dashboard → Auth → Providers.
- Hosted projects do not read `config.toml`. Enable email confirmations and set the JWT expiry and refresh-token rotation in the dashboard.
- Make a user admin by hand: `update public.profiles set role = 'admin' where id = '<uuid>';`
- Never run `seeds/01_core.sql` in production as is: it creates demo users. Achievements come from migration `20261120002000`. Places and AR experiences are content: production needs its own content load (for example the places / AR sections of the seed, or an admin import), followed by section 1 of `seeds/02_store.sql` to link the Petra AR tour.
- Image names: bundled assets are kebab-case names of what they show (`petra-treasury-camels`, `petra-monastery-above`, `petra-monastery-cave-frame`, `dalil-compass-mark`, …). Migration `20261204000900_rename_bundled_images.sql` rewrites the old names (`petra5`, `petra6`, `gate_for_petra`, `Siq`, `DeadSea`) in live rows. Place photos live in the `place-images` bucket as `<slug>/<name>.jpg` (sources and licences: `art/place-images/CREDITS.md`).
- Content facts (hours, fees, dates) and their sources: `content/SOURCES.md`. Petra's `opening_hours` holds the winter schedule; switch it on 2 March (see `docs/database/MANUAL_STEPS.md` §10a).

## Gaps closed (2026-11-20)

1. **Account deletion with Storage cleanup.** Edge Function `supabase/functions/delete-account`
   (`POST`, user JWT, 204). It removes every object under `<uid>/` in every bucket with the service role,
   then calls `auth.admin.deleteUser(uid)`. The `auth.users` delete cascades to `profiles` and fires the
   Store `BEFORE DELETE` trigger in the same transaction. `public.delete_my_account()` is revoked from
   `anon` / `authenticated` (migration `20261120002010`) because a direct call left files behind.
   `core_rls_test.sql` now asserts `authenticated` gets 42501 and checks the cascades after an
   `auth.users` delete (the GoTrue path). **iOS:** `DELETE /me` must call the function, not the RPC.
2. **Reference data in a migration.** Hosted projects never run seeds. The achievements catalog moved
   from `seeds/01_core.sql` to migration `20261120002000_reference_data.sql` (same slug expression and
   values, upsert by slug). The seed no longer inserts achievements; it stays re-runnable.
3. **Places are content, not reference data.** They stay in `seeds/01_core.sql`. Production needs a
   separate content load (see Manual steps).
4. **config.toml** declares every Edge Function's `verify_jwt` (see `functions/README.md`).
5. **Wire shape** is unchanged on purpose: REST rows stay snake_case and the iOS app maps them.
