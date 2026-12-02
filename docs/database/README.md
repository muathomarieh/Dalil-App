# Dalil database (Supabase)

Dalil's backend is **Supabase** (it replaced the original Vapor server): Postgres + PostgREST + Auth +
Storage + Edge Functions. The database itself carries the business rules (constraints, triggers, RLS,
SQL functions), so the app can talk to it almost directly. The SQL in `supabase/migrations/` is the
source of truth; these docs explain it.

## Docs in this folder

| File | What it covers |
|---|---|
| [TABLES.md](TABLES.md) | every table and view: columns, constraints, keys, indexes, triggers |
| [AUTH_AND_RLS.md](AUTH_AND_RLS.md) | sign-up, roles, grants, every RLS policy, capability matrix, Storage policies |
| [FUNCTIONS.md](FUNCTIONS.md) | every SQL function / RPC / trigger and every Edge Function |
| [SQL_GUIDE.md](SQL_GUIDE.md) | teaching walk-through of the SQL patterns used, with real snippets |
| [QUERIES.md](QUERIES.md) | every query the app runs, as SQL, plus admin and maintenance queries for the SQL editor |
| [MIGRATIONS.md](MIGRATIONS.md) | each migration in order; the forward-only workflow |
| [STORE_FLOWS.md](STORE_FLOWS.md) | checkout, webhooks, refunds, StoreKit, notifications, state machine, account deletion |
| [INTEGRATION.md](INTEGRATION.md) | how the iOS app connects |
| [TESTING.md](TESTING.md) | how the SQL tests work and how to run them |
| [MANUAL_STEPS.md](MANUAL_STEPS.md) | everything you must do by hand to go live |
| [REVIEW.md](REVIEW.md) | review of the migration: findings, fixes (migrations `2026112000300x`), what was left as is |

## Architecture

```mermaid
flowchart LR
    App["iOS app (supabase-swift)"]
    subgraph Supabase
        Auth["Auth (GoTrue)<br/>email, Apple, Google"]
        REST["PostgREST<br/>/rest/v1 tables + rpc"]
        Storage["Storage<br/>avatars, post-images, place-images, product-images, ar-models, place-audio"]
        EF["Edge Functions<br/>checkout, payment-webhook, settle-refunds,<br/>apple-entitlements, app-store-notifications,<br/>delete-account"]
        DB[("Postgres<br/>public + private schemas")]
    end
    PSP["Payment provider"]
    Apple["App Store"]
    Cron["pg_cron"]

    App -->|sign in, refresh JWT| Auth
    App -->|reads, simple writes, RPCs as anon / authenticated| REST
    App -->|upload to bucket/uid/file| Storage
    App -->|checkout, entitlements, delete account| EF
    REST --> DB
    Auth -->|auth.users trigger| DB
    EF -->|service role RPCs| REST
    EF --> Auth
    EF --> Storage
    PSP -->|webhook| EF
    Apple -->|Server Notifications v2| EF
    Cron -->|expire unpaid orders| DB
```

What goes where, and why:

| Path | Used for | Why this path |
|---|---|---|
| **PostgREST tables** (`/rest/v1/<table>`) | browsing places, posts, products, sellers; profile / settings edits; cart; seller listings; reading own orders and entitlements | RLS + column grants make direct access safe, no server code needed |
| **PostgREST RPC** (`/rest/v1/rpc/<fn>`) | search, feeds with keyset cursors, like / unlike, `set_user_type`, store config, seller hub, `my_order` | logic that one table query cannot express, or that must run atomically |
| **Edge Functions** (`/functions/v1/<fn>`) | checkout (needs the payment provider), payment webhooks, refunds, StoreKit JWS verification, Apple notifications, account deletion, AI chat (`ai-chat`, OpenAI + RAG, streamed) | network calls, secrets, signature verification, Storage cleanup: things SQL cannot do |
| **Auth** | email / password, Sign in with Apple, Google (`signInWithIdToken`), JWT refresh | replaces the server's users / refresh-token tables |
| **Storage** | avatars, post images, place images | direct upload, path stored in the row; replaces `POST /uploads` |

## Schemas

| Schema | Owner | Exposed over HTTP | Contents |
|---|---|---|---|
| `public` | Dalil | yes (PostgREST) | app tables, the two views, client RPCs, service-role RPCs (execute revoked from clients) |
| `private` | Dalil | **no** | helpers called by policies, trigger functions, internal transitions, `store_settings`, webhook / App Store logs |
| `auth` | Supabase | no (Auth API) | `auth.users`, identities, sessions. Dalil only adds the `on_auth_user_created` trigger |
| `storage` | Supabase | Storage API | `buckets`, `objects`. Dalil adds 4 buckets and 11 policies |
| `extensions` | Dalil / Supabase | no | `pgcrypto`, `pg_trgm`, `vector` (pgvector, AI chat) |

Why `private`: anything in `public` is an HTTP endpoint the moment it exists. Internal building blocks
(for example "mark this order paid", which must never be callable by a buyer) live in `private`, which
PostgREST does not expose (`config.toml [api].schemas = ["public", "graphql_public"]`). Public wrappers
add the auth checks.

## Entity-relationship diagram

All tables (`private_*` = tables in the `private` schema; `private.store_settings` and
`private.app_store_notifications` have no foreign keys). FK labels give the column and its `on delete` action.

```mermaid
erDiagram
    auth_users ||--|| profiles : "id (cascade)"
    profiles ||--|| user_settings : "user_id (cascade)"
    profiles ||--o{ user_achievements : "user_id (cascade)"
    achievements ||--o{ user_achievements : "achievement_id (cascade)"
    profiles ||--o{ posts : "author_id (cascade)"
    places |o--o{ posts : "place_id (set null)"
    profiles ||--o{ post_likes : "user_id (cascade)"
    posts ||--o{ post_likes : "post_id (cascade)"
    places ||--o| ar_experiences : "place_id (cascade)"
    profiles ||--o| seller_profiles : "user_id (cascade)"
    seller_profiles |o--o{ products : "seller_id (cascade)"
    places |o--o{ products : "place_id (set null)"
    store_currencies ||--o{ products : "currency (restrict)"
    profiles ||--o{ cart_items : "user_id (cascade)"
    products ||--o{ cart_items : "product_id (cascade)"
    profiles |o--o{ orders : "buyer_id (set null)"
    store_currencies ||--o{ orders : "currency (restrict)"
    orders ||--|{ order_items : "order_id (restrict)"
    products |o--o{ order_items : "product_id (set null)"
    seller_profiles |o--o{ order_items : "seller_id (set null)"
    orders ||--|{ order_fulfillments : "order_id (restrict)"
    seller_profiles |o--o{ order_fulfillments : "seller_id (set null)"
    store_currencies ||--o{ order_fulfillments : "currency (restrict)"
    profiles ||--o{ entitlements : "user_id (cascade)"
    products ||--o{ entitlements : "product_id (restrict)"
    orders |o--o{ private_payment_events : "order_id (restrict)"
    profiles |o--o{ private_app_store_transactions : "user_id (set null)"

    auth_users {
        uuid id PK
        text email
        jsonb raw_user_meta_data
    }
    profiles {
        uuid id PK
        text user_type
        text role
        text display_name
        int current_xp
        int level "generated"
    }
    user_settings {
        uuid user_id PK
        text language
    }
    places {
        uuid id PK
        text slug UK
        text category
        float latitude
        float longitude
    }
    ar_experiences {
        uuid id PK
        uuid place_id UK
        text model_kind
    }
    achievements {
        uuid id PK
        text slug UK
        int xp_reward
    }
    user_achievements {
        uuid user_id PK
        uuid achievement_id PK
        int xp_awarded
    }
    posts {
        uuid id PK
        uuid author_id FK
        uuid place_id FK
        text category
        int likes_count
    }
    post_likes {
        uuid user_id PK
        uuid post_id PK
    }
    store_currencies {
        text code PK
        bigint shipping_fee_minor
    }
    seller_profiles {
        uuid id PK
        uuid user_id UK
        text store_name
    }
    products {
        uuid id PK
        text kind
        uuid seller_id FK
        bigint price_minor
        text currency FK
        int stock
        text app_store_product_id UK
    }
    cart_items {
        uuid user_id PK
        uuid product_id PK
        int quantity
    }
    orders {
        uuid id PK
        uuid buyer_id FK
        text status
        bigint total_minor
        text idempotency_key
    }
    order_items {
        uuid id PK
        uuid order_id FK
        uuid product_id FK
        bigint unit_price_minor
    }
    order_fulfillments {
        uuid id PK
        uuid order_id FK
        uuid seller_id FK
        text status
        text refund_status
    }
    entitlements {
        uuid id PK
        uuid user_id FK
        uuid product_id FK
        text original_transaction_id UK
    }
    private_store_settings {
        bool id PK
        text payment_provider
        interval order_payment_timeout
    }
    private_payment_events {
        uuid id PK
        text provider
        text event_id
        uuid order_id FK
    }
    private_app_store_transactions {
        uuid id PK
        text transaction_id UK
        uuid user_id FK
    }
    private_app_store_notifications {
        uuid id PK
        text notification_uuid UK
        text outcome
    }
```

## Run it locally

### Path 1: plain Postgres + the shim (what was actually used)

No Docker or Supabase CLI needed, only Postgres (the checks ran on Homebrew Postgres 18).
`supabase/tests/_local_shim.sql` recreates the minimum of Supabase: the roles `anon`, `authenticated`,
`service_role` (bypassrls), `supabase_auth_admin`; schemas `auth`, `storage`, `extensions`; a small
`auth.users`, `auth.uid()` / `auth.jwt()` / `auth.role()` reading `request.jwt.claims`; `storage.buckets`,
`storage.objects`, `storage.foldername()`; and Supabase's default grants on `public`. **Never run it on a
real Supabase project.**

From the repo root:

```bash
DB=dalil_check
dropdb --if-exists $DB && createdb $DB
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/_local_shim.sql
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -d $DB -f "$f" || break; done
for f in supabase/seeds/*.sql;      do psql -v ON_ERROR_STOP=1 -d $DB -f "$f" || break; done
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/core_rls_test.sql    # prints core_rls_test: OK
psql -v ON_ERROR_STOP=1 -d $DB -f supabase/tests/store_rls_test.sql   # all assertions passed
```

Limits of this path: no Auth API (demo users get no password on the shim), no Storage API, no PostgREST,
no Edge Functions, no pg_cron. It verifies the SQL: schema, RLS, grants, triggers, functions.

### Path 2: Supabase CLI (full local stack)

Needs Docker and the Supabase CLI. Not yet run for this project.

```bash
supabase start                 # Postgres 17, Auth, PostgREST, Storage, Studio; applies migrations + seeds
supabase db reset              # drop and re-apply migrations + seeds/*.sql
supabase functions serve       # Edge Functions on http://127.0.0.1:54321/functions/v1/<name>
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f supabase/tests/core_rls_test.sql
```

Ports (from `config.toml`): API 54321, DB 54322, Studio 54323, Inbucket (test email) 54324. Auth
providers read `SUPABASE_AUTH_EXTERNAL_*` from the environment or `supabase/.env` (git-ignored); Edge
Function secrets from `supabase/functions/.env` or `--env-file`. Demo accounts after seeding:
`traveler@dalil.dev`, `business@dalil.dev`, `madaba@`, `deadsea@`, `wadirum@dalil.dev`, password
`DalilDemo123!`. The seed switches the payment provider to `mock`.

## Known gaps

Things the SQL does not do (yet), so you are not surprised:

- **Seller / product image strings are not validated.** `seller_profiles.logo_url` / `cover_url` and
  `products.image_urls` accept any string up to 2048 characters (paths in `product-images`, asset names or
  external URLs); unlike avatars and post images there is no "must be under `<uid>/`" check.
- **Nothing awards achievements / XP at runtime.** `private.grant_achievement` exists but is in `private`
  (not reachable from supabase-js or Edge Functions). `stamps_collected` / `places_visited` never change.
  Same as the old server, which only seeded them.
- **Edge Functions have never run on Supabase.** Only syntax-checked. Test with a staging project and a
  Sandbox purchase before launch.
- **No OCSP revocation check** of Apple certificates (the server had one).
- **Production payment provider is `disabled`.** Checkout answers 503 until a real provider is added.
- **Product search has no Arabic infix match.** Places and posts combine prefix full-text with a trigram
  `like`; products only get the PostgREST `fts` prefix filter. The unused `products.search_text` column and
  its trigram index were dropped (`20261120003020`); a `search_products` RPC would add them back.
- **A payment that succeeds after its order was cancelled** (expired) is logged as a `WARNING` only; the
  money must be refunded by hand (no automatic refund record for a never-paid order).
- **Auth email links are not handled by the app** (no URL scheme / `auth.session(from:)` yet).
- **AI chat is not live.** Migration `20261202001000`, the `ai-chat` function and the knowledge base
  ingestion still need the owner steps in [MANUAL_STEPS.md](MANUAL_STEPS.md) §6–7 and [../AI_PLAN.md](../AI_PLAN.md) §8.
  A request counts against the daily cap even if OpenAI then fails.
- **Places content is not a migration.** Production needs its own content load ([MANUAL_STEPS.md](MANUAL_STEPS.md)).
