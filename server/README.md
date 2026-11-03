# Dalil Server

Vapor 4 (Swift 6) + PostgreSQL + Fluent backend for the Dalil iOS app.
The API contract is [`../docs/API.md`](../docs/API.md); this server implements §0–§6 (Store §7 is the next phase).

## Requirements

- Swift **6.2+** toolchain (Xcode 26+). A transitive dependency (`swift-configuration`) needs tools 6.2.
  On a Mac with several Xcodes, prefix commands with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- PostgreSQL 14+ (developed against Homebrew `postgresql@18`).

## Run locally

```bash
# 1. Postgres
brew services start postgresql@18          # or: pg_ctl -D .pgdata -l .pgdata/log start
createdb dalil_dev
createdb dalil_test

# 2. Environment (optional in development — sensible defaults are built in)
cp .env.example .env                        # then edit; `.env` is gitignored
# Without .env, DATABASE_URL defaults to postgres://$USER@localhost:5432/dalil_dev

# 3. Migrate, seed, serve
swift run App migrate --yes
swift run App seed                          # idempotent; add --skip-demo-users for reference data only
swift run App serve --port 8080             # http://localhost:8080/v1, health at /health
```

To reset the database: `swift run App migrate --revert --yes && swift run App migrate --yes`.

### Dev-only seed accounts

| Email | Password | Type |
|---|---|---|
| `traveler@dalil.dev` | `DalilDemo123!` | Traveler (has 2 achievements and 1 post) |
| `business@dalil.dev` | `DalilDemo123!` | Business |

These exist only for local development. Never seed them into production (`seed --skip-demo-users`).

Seeded content mirrors the iOS `SampleData`: Petra, The Siq and Dead Sea (stable ids
`7782cc42-…`, `76211455-…`, `0e721471-…`), the Al-Khazneh AR experience, and 12 attraction achievements.

## Test

```bash
swift test
```

Tests run against the `dalil_test` database (override with `DATABASE_URL_TEST`). The schema is
reverted and re-migrated once per run and all tables are truncated before each test, so the database
can contain anything. Uploaded test files go to `Storage/test/`.

## Layout

```
Sources/App
├── entrypoint.swift, configure.swift, routes.swift
├── Core
│   ├── Config        AppConfig — every env var, validated at boot
│   ├── Errors        APIError / {error, code, reason}
│   ├── Middleware    APIErrorMiddleware, RateLimitMiddleware (no-op limiter hook)
│   ├── Pagination    Page<T>, opaque keyset cursor over (created_at desc, id desc)
│   ├── Database      FeatureModule registry, SQL helpers
│   └── Commands      `seed`
└── Features/<Feature>/{Models,Migrations,DTOs,Controllers,Services}
    Auth · Users · Places (incl. AR) · Posts · Achievements · Uploads
```

Each feature is a `FeatureModule` exposing its migrations and routes; `Features.all` lists them in
dependency order. The Store (§7) is added as one more module (`Features/Store`, migrations named
`2026_11_xx_09xx_*`) — `users.role` / `users.user_type` already distinguish Business sellers.

## Implementation notes

- **Auth** — bcrypt passwords; HS256 access JWT (15 min; `sub`, `exp`, `iat`, `typ`, `role`);
  opaque 256-bit refresh tokens stored as SHA-256 hashes, rotated atomically
  (`UPDATE … WHERE revoked_at IS NULL RETURNING`), reuse of a revoked token revokes the whole family.
  Apple / Google identity tokens are verified against their JWKS by vapor/jwt with `aud` =
  `APPLE_BUNDLE_ID` / `GOOGLE_CLIENT_ID`; accounts link by **verified** email only.
- **Likes** — `post_likes (user_id, post_id)` composite PK; `posts.likes_count` maintained by an
  `AFTER INSERT OR DELETE` trigger, so like/unlike are single idempotent statements.
- **Search** — generated, GIN-indexed `places.search_vector` (`simple` config, weighted
  name > subtitle > description); queries are prefix matches (`pet` → Petra).
- **Uploads** — `POST /v1/uploads` returns a presigned ticket. `local` driver: HMAC-signed
  `PUT /v1/uploads/local/:key` (10 MB max, content sniffed against the declared type, single use),
  files served from `Storage/media` at `/media/<key>`. `s3` driver: SigV4 query-presigned PUT
  (path-style; works with R2/MinIO/AWS). Only URLs under `MEDIA_BASE_URL` are accepted for
  `avatarURL` / `imageURLs`.
- **Account deletion** — `DELETE /v1/me` deletes the user row; every owned table references it with
  `ON DELETE CASCADE`.

## Environment variables

| Variable | Required in prod | Default (dev) | Purpose |
|---|---|---|---|
| `DATABASE_URL` | yes | `postgres://$USER@localhost:5432/dalil_dev` | Postgres URL; `?tlsmode=require` etc. |
| `DATABASE_URL_TEST` | — | `postgres://$USER@localhost:5432/dalil_test` | Used by `swift test` |
| `JWT_SECRET` | yes (≥ 32 bytes) | insecure dev value | HS256 key; also derives the local-upload HMAC key |
| `APPLE_BUNDLE_ID` | yes | `com.muath.Dalil` | Expected `aud` of Apple identity tokens |
| `GOOGLE_CLIENT_ID` | yes | placeholder | Expected `aud` of Google ID tokens |
| `PUBLIC_BASE_URL` | yes | `http://localhost:8080` | Origin used to build local upload URLs |
| `STORAGE_DRIVER` | — | `local` | `local` or `s3` |
| `MEDIA_BASE_URL` | if `s3` | `$PUBLIC_BASE_URL/media` | Prefix of public image URLs |
| `LOCAL_STORAGE_PATH` | — | `./Storage` (`./Storage/test` in tests) | Root for the local driver |
| `S3_ENDPOINT`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | if `s3` | — | Bucket credentials |
| `S3_REGION` | — | `auto` | SigV4 region (`auto` for R2) |
| `BCRYPT_COST` | — | `12` (`4` in tests) | Password hashing cost |
| `LOG_LEVEL` | — | `info` | Vapor log level |

In `production` the server refuses to boot and lists every missing required variable.

## Docker (deployment, later)

```bash
cp .env.example .env   # fill in production values + POSTGRES_PASSWORD
docker compose up -d db
docker compose run --rm migrate
docker compose run --rm app seed --skip-demo-users --env production
docker compose up -d app
```

The app listens on `127.0.0.1:8080`; put Caddy (auto-HTTPS) in front, per `docs/PLAN.md` D7.
