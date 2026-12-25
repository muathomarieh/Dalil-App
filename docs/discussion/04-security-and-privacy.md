# 4. Security, privacy and hashing

## Summary: what is hashed, encrypted or signed

| Data | How it is protected | Where |
|---|---|---|
| User passwords | **Hashed with bcrypt** (salted, slow hash) by Supabase Auth. The app and Dalil's own code never store or see the hash | Supabase Auth (`auth.users`) |
| Sign in with Apple / Google nonce | **SHA-256** of a 32-byte random value. The provider gets the hash, Supabase gets the original and compares | `Services/Auth/AuthNonce.swift` (CryptoKit) |
| Session tokens (access + refresh) | Kept in the **iOS Keychain** (hardware-backed encrypted storage), never in UserDefaults or files | supabase-swift `KeychainLocalStorage` |
| Access tokens | **JWT signed by Supabase**, valid 15 minutes. Refresh tokens rotate on every use | Supabase Auth config |
| Apple Watch sign-in | One-time **hashed magic-link token**, made on the server and verified once by the watch. No password crosses to the watch | `watch-session` function |
| Data in transit | **HTTPS (TLS)** for every request. Plain HTTP is allowed only for `localhost` in Debug builds | App Transport Security, `Info.plist` |
| Data at rest | Supabase encrypts its database and storage disks (AES-256, per Supabase's security documentation) | Supabase platform |
| App Store purchases | Apple's **JWS signature** (ES256) is verified, through a 3-certificate chain, against a pinned Apple Root CA G3 (checked by its SHA-256 fingerprint) | `_shared/apple.ts` |
| Payment webhooks | **HMAC-SHA256** of the raw body with a shared secret, compared in constant time | `_shared/payments/mock.ts`, `_shared/http.ts` |
| AI knowledge chunks | **SHA-256 content hash** to detect changed text, so only new chunks are re-embedded. Used for change detection, not security | `tools/rag/ingest.py` |
| Training images | **Perceptual hash** (ImageHash) to remove near-duplicates and stop train/test leakage. Used for data quality, not security | `ml/landmark-recognition` |

### Why bcrypt for passwords

A password must never be stored as plain text or with a fast hash such as SHA-256 alone. bcrypt
adds a random **salt** to every password, so two users with the same password get different hashes
and precomputed rainbow tables don't work. It is also deliberately **slow** (tunable cost), which
makes brute-force guessing expensive. Dalil does not implement password storage itself. It uses
Supabase Auth, which is built for this. Passwords must be at least 8 characters, and email
confirmation is required before the first sign-in.

### Why a hashed nonce for Apple and Google sign-in

The app creates a random nonce (32 bytes from the system's cryptographically secure random number
generator) and sends its **SHA-256 hash** to Apple or Google. That hash ends up inside the signed ID
token. The app then sends the token plus the **original** nonce to Supabase, which hashes it and
checks that it matches. A stolen ID token can't be replayed, because the attacker doesn't know the
original nonce. `skip_nonce_check = false` enforces this on the server.

## Authentication

| Method | Implementation |
|---|---|
| Email + password | Supabase Auth, email confirmation on, minimum 8 characters |
| Sign in with Apple | `AuthenticationServices` → ID token → `signInWithIdToken` with nonce |
| Google Sign-In | GoogleSignIn SDK → ID token → `signInWithIdToken` with nonce |
| Apple Watch | Signs in through the paired iPhone with a one-time token (see above) |

- Access token lifetime: **15 minutes**. Refresh tokens **rotate**: each refresh issues a new one,
  and an old one is accepted for only 10 seconds (protects against stolen refresh tokens).
- Anonymous sign-in and manual identity linking are **off**.
- Every request carries the user's JWT. The server, not the app, decides who the user is.

## Authorization: three layers in the database

Every request to the database passes three checks:

1. **Grants** (table, column and function privileges): may this role touch this table or column at all?
2. **Row-Level Security (RLS)**: which rows may it read or change? There are 77 policies on all 28 tables.
3. **Triggers and check constraints**: is the new data valid?

Examples:
- A user can edit only their own posts and profile (`author_id = auth.uid()`).
- **Column-level grants** stop a user from changing protected columns such as `role`, XP, level,
  `likes_count` or a seller's rating, even on their own row.
- The `role` column (`traveler`, `business`, `admin`) cannot be read by other users and can never
  become `admin` through sign-up. Admins are set by hand on the server only.
- Supabase grants everything by default, so every migration starts with `revoke all` and then
  grants only what is needed (principle of **least privilege**).
- Internal tables live in a `private` schema that the public API does not expose.

## Secrets management

| Secret | Where it lives | In the app? |
|---|---|---|
| Supabase publishable (anon) key | Build configuration (`Secrets.xcconfig`, git-ignored) → `Info.plist` | Yes. It is meant to be public, and RLS protects the data |
| Supabase service-role key | Server functions only (injected by Supabase), local `.env` (git-ignored) | **Never** |
| OpenAI API key | Supabase function secrets | **Never** |
| Payment / cron secrets | Supabase function secrets (at least 32 random bytes) | **Never** |
| App Store Connect API key | Developer machine only, outside the repo | **Never** |

The rule: anything that could cost money or bypass security stays on the server. The app only
holds the publishable key plus the signed-in user's own token.

## Protecting against abuse and common attacks

| Threat | Protection |
|---|---|
| SQL injection | No SQL is built from strings in the app. PostgREST and parameterised SQL functions are used. Functions set a fixed `search_path` (100 places in the migrations), so they can't be tricked into calling an attacker's function |
| Privilege escalation | Column grants, RLS, `role` never writable by users. The `security definer` functions (which run with elevated rights) have `execute` revoked from `PUBLIC` and granted only to the roles that need them |
| Replay of sign-in tokens | SHA-256 nonce (above) |
| Forged purchases | Apple's JWS signature verified on the server against Apple's pinned root certificate |
| Forged payment webhooks | HMAC-SHA256 signature, constant-time comparison, each event applied exactly once |
| Double charge / double order | Checkout takes an **idempotency key**, so the same request twice returns the same order |
| Overselling stock (race condition) | Checkout runs in one transaction and locks the cart and product rows (`SELECT … FOR UPDATE`) |
| AI cost abuse | Per-user daily limits on the server: 30 chat questions, 8,000 spoken characters, 600 seconds of transcription (reset at midnight Jordan time). Answers are capped at 600 output tokens |
| Oversized or harmful uploads | Storage buckets limit file size (10 MB images, 25 MB 3D models) and MIME types (JPEG, PNG, HEIC, MP3). Users can write only inside their own `<user-id>/` folder |
| Cheating on XP / likes | Counters and XP are computed by database triggers. The client can't write them |

## Privacy

- **Location** is requested only on the Emergency screen, only "while using the app", and is never
  sent to Dalil's server. The address and hospital search use Apple Maps.
- **Microphone and speech:** the wake word is recognised **on the device** (Apple's `SpeechAnalyzer`), so
  nothing is sent while the app only waits for it. When the user asks a question, a short recording of it (30
  seconds at most) goes to `ai-transcribe`, which has OpenAI turn it into text. Dalil does not store the recording.
- **Photo challenge:** the photo is classified **on the device** with Core ML. It is never uploaded.
- **Account deletion** (required by the App Store): the `delete-account` function first deletes every
  file the user uploaded in every bucket, then the account. Database rows are removed by cascade.
  It sweeps the files a second time in case anything was uploaded during the deletion.
- **No third-party tracking or analytics SDKs.** Encryption is limited to standard HTTPS, so the app
  declares `ITSAppUsesNonExemptEncryption = NO` for export compliance.
- The public website has a privacy policy and terms (`website/privacy`, `website/terms`).

## Honest limitations

- Profile text, posts and chat history are stored in plain text in the database (protected by RLS
  and Supabase's disk encryption, but not encrypted per user). This is normal for a social app,
  because the server must be able to search and show them.
- Uploaded images and audio are in **public** buckets. Anyone with the exact URL can view them, which
  is intended for content that is shown publicly anyway. Paths contain random UUIDs.
- An access token stays valid until it expires (at most 15 minutes) even after sign-out or deletion.
  The app signs out locally at once.
