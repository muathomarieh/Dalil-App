# 5. Database and backend

Full reference: [`docs/database/`](../database/README.md) (tables, policies, functions, every query).

## Database choice

**PostgreSQL 17**, hosted by Supabase in Frankfurt (`eu-central-1`). It was chosen over a NoSQL
store (for example Firebase Firestore) for these reasons:
- The data is relational: users, places, posts, likes, orders, order items, sellers, products.
- It supports **transactions** and **constraints** (foreign keys, checks, unique), which the store
  needs (stock, payments, idempotency).
- **Row-Level Security** lets authorization live next to the data.
- Extensions give vector search (pgvector), fuzzy search (pg_trgm) and scheduled jobs (pg_cron).

## Schemas

| Schema | Exposed to the API? | Contents |
|---|---|---|
| `public` | Yes (through PostgREST, protected by grants + RLS) | App tables and the functions the app may call |
| `private` | **No** | Internal settings, payment events, App Store transactions, helper functions |
| `auth` | No (managed by Supabase Auth) | Users, hashed passwords, sessions, identities |
| `storage` | Through the Storage API | File metadata and storage policies |
| `extensions` | No | pgvector, pg_trgm, pgcrypto |

## Tables (28)

| Area | Tables |
|---|---|
| Users | `profiles`, `user_settings` |
| Places and content | `places`, `ar_experiences`, `place_reviews`, `photo_challenge_completions` |
| Gamification | `achievements`, `user_achievements` (XP, level, title and stamps are columns on `profiles`) |
| Community | `posts`, `post_likes`, `post_comments` (plus the views `posts_feed` and `post_comments_feed`) |
| AI | `knowledge_chunks` (text plus a 1536-dimension vector), `ai_conversations`, `ai_messages`, `ai_usage` |
| Store | `seller_profiles`, `products`, `cart_items`, `orders`, `order_items`, `order_fulfillments`, `entitlements`, `store_currencies` (plus the view `active_entitlements`) |
| Support | `bug_reports` |
| Private | `private.store_settings`, `private.payment_events`, `private.app_store_transactions`, `private.app_store_notifications` |

Key design choices:
- **UUID primary keys** everywhere (`profiles.id` is the Supabase Auth user id).
- **Foreign keys with `ON DELETE CASCADE`** from user data to `profiles` to `auth.users`, so
  deleting an account removes its data.
- **Money in minor units** (integers, for example 55.000 JOD = 55000) with a currency code.
  Floating-point numbers are never used for money.
- **Normalization:** the schema is normalized, with each fact stored in one place and linked by
  foreign keys. A few counters (`likes_count`, ratings, review counts) are deliberately denormalized
  for speed, and triggers keep them correct.

## Business logic in the database

- **Triggers (45):** create the profile when a user signs up (`handle_new_user`), keep like counts, give
  XP and achievements, update ratings, settle orders.
- **SQL functions (RPCs, 96 in total):** `search_places`, `list_posts`, `like_post`,
  `set_user_type`, `checkout`, `my_order`, `seller_*`, `ai_chat_start` / `ai_chat_finish`,
  `match_knowledge_chunks` and more.
- **Checkout is one transaction:** it locks the cart and product rows (`SELECT … FOR UPDATE`),
  checks the stock, creates the order and its items, and is **idempotent** (the same idempotency
  key returns the same order).
- **Scheduled job (pg_cron):** `dalil-expire-pending-orders` cancels unpaid orders and releases
  their stock.

## Security in the database

See [Security](04-security-and-privacy.md). In short: every table has RLS turned on (77 policies),
grants are per column, every migration starts from `revoke all`, functions set a fixed
`search_path`, and the `private` schema is not reachable from the API.

## Search and pagination

- **Full-text and fuzzy search:** a lower-cased search column with a **GIN trigram index** (pg_trgm),
  so "petra", "Petr" and spelling mistakes still match.
- **Vector search:** an **HNSW index** with cosine distance on `knowledge_chunks.embedding` (pgvector).
- **Keyset pagination** (not `OFFSET`): every list returns a page plus an opaque cursor built from
  the last row's sort keys. It stays fast on large tables and doesn't skip or repeat rows when new
  rows arrive.

## File storage (Supabase Storage)

| Bucket | Content | Size limit | Allowed types |
|---|---|---|---|
| `avatars` | Profile photos | 10 MB | JPEG, PNG, HEIC |
| `post-images` | Community post photos | 10 MB | JPEG, PNG, HEIC |
| `place-images` | Place photos | 10 MB | JPEG, PNG, HEIC |
| `product-images` | Store product photos | 10 MB | JPEG, PNG, HEIC |
| `ar-models` | 3D monument models (USDZ) | 25 MB | USDZ / USD |
| `place-audio` | Narration MP3s, one per place and language | 10 MB | MP3 |

Users upload directly to `<bucket>/<their user id>/<random uuid>.<ext>`. A storage policy allows
writing only inside their own folder. Database rows store the **path**, and the app turns paths into URLs.

Narration example: `place-audio/petra/narration.en.mp3`. The `places` table stores its public URL in
`narration_url_en` / `narration_url_ar`.

## Server functions (Supabase Edge Functions, TypeScript on Deno)

| Function | Purpose | Needs sign-in |
|---|---|---|
| `ai-chat` | AI guide with RAG, streamed answer, daily limit | Yes |
| `ai-voice` | Text-to-speech for the oryx (OpenAI Realtime), daily allowance | Yes |
| `ai-transcribe` | Speech-to-text for spoken questions (iPhone and Apple Watch), daily allowance | Yes |
| `watch-session` | One-time token so the watch signs in through the iPhone | Yes |
| `checkout` | Create an order atomically and start the payment | Yes |
| `payment-webhook` | Receive payment provider events (signature checked) | No, uses a signature instead |
| `settle-refunds` | Process refunds (scheduled) | Service key or cron secret |
| `apple-entitlements` | Verify an App Store purchase and grant the item | Yes |
| `app-store-notifications` | Apple's server notifications: refunds, renewals | No, uses a signed payload instead |
| `delete-account` | Delete the user's files, then the account | Yes |

Errors always use one JSON shape: `{ "error": true, "code": "...", "reason": "..." }`.

## Migrations and environments

- **41 ordered SQL migration files** (`supabase/migrations/`, named by timestamp). The database is
  rebuilt from them, so every change is versioned in Git and can be reviewed.
- **Seed data** (`supabase/seeds/`) for local development.
- **Local stack:** `supabase start` runs the same Postgres, Auth, Storage and functions in Docker.
- **API contract first:** [`docs/API.md`](../API.md) defines shapes, rules and errors. Migrations
  implement it, and the app's tests check that every column the app selects exists in the migrations.
