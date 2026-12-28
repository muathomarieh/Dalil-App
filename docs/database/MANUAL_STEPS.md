# Manual steps

Everything you must do by hand, in order, to take the Supabase backend live. Gathered from
`supabase/NOTES_CORE.md`, `supabase/NOTES_STORE.md`, `supabase/functions/README.md`, `config.toml` and the
migrations. Do it on a **staging** project first, then repeat on production.

Values used below: bundle id `com.eightbitbiss.Dalil`, project ref `<ref>`.

## Live project

The single Dalil project for now (production; there is no separate staging project yet).

| | |
|---|---|
| Name | Dalil (org 8bitbiss, free plan) |
| Ref | `dmsfpwiwevgnjmhgmbxr` |
| Region | eu-central-1 (Frankfurt) |
| URL | `https://dmsfpwiwevgnjmhgmbxr.supabase.co` |
| App Store notification URL | `https://dmsfpwiwevgnjmhgmbxr.supabase.co/functions/v1/app-store-notifications` |
| Keys | Dashboard → Project Settings → API Keys (never commit them; publishable key goes in `Secrets.xcconfig`) |

Deployed 2026-11-20/21 through the Supabase MCP (not the CLI):

- All 26 migrations applied in order, unchanged. Remote `schema_migrations` versions are the apply
  timestamps (`20261120132557`…), **not** the repo file timestamps, because `apply_migration` assigns its
  own. Before the first `supabase db push` from the CLI, align the history so nothing re-runs:
  `supabase migration repair --status reverted <the 26 remote versions>` then
  `supabase migration repair --status applied <the 26 repo versions>` (see `supabase migration list`).
- Content loaded (production-safe parts of the seeds only): places `petra`, `siq`, `dead-sea` (later the
  two castles); AR experience `petra-treasury`. **Pending (2026-12-02):** the app now covers only Petra,
  Qusayr Amra and Qasr Kharana, in English and Arabic; run §10a to bring the live project in line; `com.dalil.ar.petra.premium` linked to `petra` (`seeds/02_store.sql` §1).
  No demo users, posts, sellers or listings; payment provider stays `disabled`.
- All 6 Edge Functions deployed (verify_jwt as in §7). Secrets are **not** set yet (§6).

## 1. Create the project

- [x] ✅ supabase.com → New project. Region: the closest to Jordan that the plan offers (a European region
      such as Frankfurt is ~60–80 ms from Amman). Save the database password in your password manager.
- [x] ✅ Note the project ref, the URL `https://<ref>.supabase.co`, the **publishable (anon) key** and the
      **service role / secret key** (Dashboard → Project Settings → API). The service key never goes in the app.

## 2. Link the CLI and push the schema

```bash
brew install supabase/tap/supabase
cd <repo>
supabase login
supabase link --project-ref <ref>
supabase db push            # applies supabase/migrations/* in order
```

- [x] ✅ `db push` applies all 26 migrations, including the reference data (12 achievements, 6 App Store
      products, 3 currencies, `store_settings` with provider `disabled`). It does **not** run seeds.
      (Live project: applied via MCP instead; see "Live project" about the migration history.)
- [x] ✅ Check: Table Editor shows the tables; `select count(*) from public.achievements;` = 12.


## 3. Auth settings in the dashboard

Hosted projects ignore `config.toml`, so copy its values:

- [ ] Authentication → Sign In / Providers → **Email**: enabled, **Confirm email on**, minimum password 8.
- [ ] Project Settings → JWT Keys → Legacy JWT Secret: access token expiry **900** s (optional; Supabase's
      default of 3600 s is also fine). Refresh token rotation (reuse interval 10 s) is on by default; nothing to do.
- [ ] Anonymous sign-ins **off**; manual linking **off**.
- [ ] Later, on the Pro plan only: Authentication → Attack Protection → **leaked password protection on**
      (HaveIBeenPwned check). The free plan doesn't offer it.
- [x] URL configuration (done 2026-12-21: Site URL `dalil://`): Site URL (your site or app URL), redirect URLs `com.eightbitbiss.Dalil://login-callback` and `dalil://reset-password` (Forgot Password: the reset email opens the app there; without it Supabase sends users to the Site URL).
      Until the app registers that URL scheme and handles the link, confirmation emails land on the Site URL;
      make sure that page tells people to go back to the app and sign in.

## 4. Sign in with Apple

- [ ] Apple Developer → Identifiers → the app id `com.eightbitbiss.Dalil` has **Sign in with Apple** enabled.
- [ ] Dashboard → Auth → Providers → **Apple**: enabled; **Client IDs** = `com.eightbitbiss.Dalil` (native
      `signInWithIdToken` only needs the bundle id).
- [ ] Only if you add the web OAuth flow later: create a **Services ID** and a Sign in with Apple **key**
      (.p8, Key ID, Team ID), generate the client secret, add the Services ID to Client IDs
      (comma-separated) and paste the secret. Locally these are `SUPABASE_AUTH_EXTERNAL_APPLE_CLIENT_ID` /
      `SUPABASE_AUTH_EXTERNAL_APPLE_SECRET`.
- [ ] Nonce checks stay on (`skip_nonce_check = false`): the app must send the raw nonce it hashed into
      the Apple request.

## 5. Google

- [ ] Google Cloud Console → Credentials: the **iOS** OAuth client id (same as `GOOGLE_CLIENT_ID` in
      `Dalil/Config/*.xcconfig`). Create a **Web** client id too if the dashboard asks for a secret.
- [ ] Dashboard → Auth → Providers → **Google**: enabled; Client IDs include the iOS client id; client
      secret = the Web client's secret. Locally: `SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID` /
      `SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET`, plus `SUPABASE_AUTH_SITE_URL`.
- [ ] Info.plist keeps the reversed client id URL scheme in sync.

## 6. Edge Function secrets

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected automatically.

**Live project: NOT set yet — do this first.** Storing secrets through the MCP was paused by Supabase,
so set them by hand in Dashboard → Edge Functions → Secrets (Add new secret), or with the CLI below:

- [ ] `APPLE_BUNDLE_ID` = `com.eightbitbiss.Dalil` (matches `PRODUCT_BUNDLE_IDENTIFIER` of the app target)
- [ ] `DALIL_ENV` = `production`
- [ ] `CRON_SECRET` = a fresh random value. Generate it locally and paste it, never commit it:
      `openssl rand -hex 32`
- [ ] `APPLE_APP_APPLE_ID` = numeric App Store app id (App Store Connect → App Information → Apple ID),
      once the app record exists.
- [ ] `OPENAI_API_KEY` = an OpenAI key with a monthly spend limit (AI chat). Optional: `OPENAI_CHAT_MODEL`
      (default `gpt-6-luna`), `OPENAI_EMBEDDING_MODEL`, `OPENAI_REASONING_EFFORT`, `AI_DAILY_LIMIT` (30 per
      user per Amman day), `AI_MAX_OUTPUT_TOKENS` (600).

Until they exist:

| Function | Without the secrets |
|---|---|
| `apple-entitlements` | every verified purchase answers 500 `Server misconfigured (APPLE_BUNDLE_ID missing)` |
| `app-store-notifications` | every well-formed `signedPayload` answers 500 (same reason), so Apple retries and refunds / renewals are not applied |
| `settle-refunds` | the `X-Cron-Secret` path is refused (401); the service-role bearer path still works |
| `checkout`, `payment-webhook` | work (provider `disabled` → 503 / 404). Without `DALIL_ENV=production` the guard that refuses the `mock` provider and Xcode transactions in production is **off** |
| `delete-account` | works (no custom secret) |
| `ai-chat` | 500 `Server misconfigured` before any question is counted |

Where `CRON_SECRET` must match: only the scheduler that will call `settle-refunds` (§15: a pg_cron +
pg_net job sending header `X-Cron-Secret`). No such job exists yet; the only pg_cron job,
`dalil-expire-pending-orders`, runs SQL directly and needs no secret. When you add the settle-refunds job,
keep the secret in Vault (`select vault.create_secret('<value>', 'dalil_cron_secret');`) and read it in the
job from `vault.decrypted_secrets`, so the same value lives only in Vault and the Edge Function secret.

Production:

```bash
supabase secrets set \
  APPLE_BUNDLE_ID=com.eightbitbiss.Dalil \
  APPLE_APP_APPLE_ID=<numeric App Store app id> \
  DALIL_ENV=production \
  CRON_SECRET=$(openssl rand -hex 32)
```

Staging / dev only (the `mock` provider):

```bash
supabase secrets set PAYMENT_WEBHOOK_SECRET=$(openssl rand -hex 32)
```

- [ ] Without `APPLE_APP_APPLE_ID` only Sandbox transactions are accepted.
- [ ] **Never** set `APPLE_ALLOW_XCODE_TRANSACTIONS` in production (it accepts unsigned Xcode transactions;
      the code also refuses it when `DALIL_ENV=production`).
- [ ] Never set `PAYMENT_WEBHOOK_SECRET` / the `mock` provider in production (refused when `DALIL_ENV=production`).

## 7. Deploy the Edge Functions

```bash
supabase functions deploy checkout apple-entitlements delete-account \
  payment-webhook app-store-notifications settle-refunds
supabase functions deploy ai-chat   # after migration 20261202001000 and OPENAI_API_KEY
supabase functions deploy ai-voice  # after migration 20261208000100; same OPENAI_API_KEY
supabase functions deploy ai-transcribe watch-session  # after migration 20261215000100 (Apple Watch)
```

Then fill the AI knowledge base (dry run first; `--yes` makes the paid embedding calls, under $0.01 for
the 9 places):

```bash
SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… OPENAI_API_KEY=… python3 tools/rag/ingest.py
SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… OPENAI_API_KEY=… python3 tools/rag/ingest.py --yes
```

`config.toml` sets `verify_jwt` per function, which the CLI applies on deploy:

| Function | verify_jwt |
|---|---|
| `checkout`, `apple-entitlements`, `delete-account`, `ai-chat`, `ai-voice`, `ai-transcribe`, `watch-session` | true |
| `payment-webhook`, `app-store-notifications`, `settle-refunds` | **false** (they authenticate the caller themselves) |

- [x] ✅ Check in Dashboard → Edge Functions that the three `false` ones show "Verify JWT: off". If not,
      redeploy them with `--no-verify-jwt`. (Live project: all 6 deployed, verify_jwt as in the table,
      boot logs clean.)

## 8. pg_cron (unpaid-order expiry)

- [x] ✅ Nothing to enable by hand: on Supabase, migration `20261120003030` runs
      `create extension if not exists pg_cron with schema pg_catalog` and schedules the job, and fails
      the push if that does not work.
- [x] ✅ Check the job exists: `select * from cron.job where jobname = 'dalil-expire-pending-orders';`
      (Live project: present, `* * * * *`, active.)
- [ ] Only if it is missing (for example pg_cron was disabled later), create it:

```sql
select cron.schedule('dalil-expire-pending-orders', '* * * * *',
                     'select private.expire_pending_orders(100)');
```

## 9. App Store Connect

- [ ] Create the 6 In-App Purchase products with exactly these ids (they match migration `20261120002000`
      and `Dalil.storekit`): `com.dalil.ar.petra.premium`, `com.dalil.ar.jerash.premium`,
      `com.dalil.guide.amman.food`, `com.dalil.guide.wadirum.nightsky`, `com.dalil.cosmetic.frame.golden`,
      `com.dalil.pro.monthly` (auto-renewing subscription).
- [ ] App Information → **App Store Server Notifications**: Version 2, both **Production** and **Sandbox**
      URL `https://<ref>.supabase.co/functions/v1/app-store-notifications`.
- [ ] No App Store Server API key (.p8 / Issuer ID) is needed: the code verifies JWS locally.

## 10. Production content (places)

Places and AR experiences are content, not migrations.

- [x] ✅ Load production places (an adapted copy of the places / AR sections of `seeds/01_core.sql`, or an
      admin import through the dashboard). **Do not** run `01_core.sql` as is: it creates demo users.
      (Live project: superseded by §10a, which loads the three places with Arabic text.)
- [x] ✅ Then run **section 1 only** of `seeds/02_store.sql` (one `update`) to link the Petra AR tour to the
      `petra` place. **Do not** run section 2 (demo sellers, provider `mock`).
- [ ] Upload place images to the `place-images` bucket (as an admin or from the dashboard) if you use
      storage paths instead of asset names.

## 10a. Three places, Arabic text and narration (2026-12-02)

Run in the SQL editor (or with the MCP `apply_migration` / `execute_sql`), in this order. The live
project runs Postgres 17, which migration 2 needs (`ALTER COLUMN … SET EXPRESSION`).

- [ ] `supabase/migrations/20261202000100_desert_castles_achievement.sql`: replaces achievement
      `dead-sea` with `desert-castles` (grants of `dead-sea` cascade away and their XP is taken back).
- [ ] `supabase/migrations/20261202000200_place_arabic_content.sql`: `*_ar` columns; search covers Arabic.
- [ ] `supabase/migrations/20261202000300_place_audio.sql`: bucket `place-audio` + `narration_url_en` / `_ar`.
- [ ] `supabase/content/20261202_focus_three_places.sql`: deletes `siq` and `dead-sea`, upserts the three
      places (English + Arabic) and their AR rows, and aborts unless exactly those three remain.
      Check: `select slug, name_ar, narration_url_en from public.places;` → 3 rows; `search_places('البتر')` → Petra.
- [ ] Make the narration MP3s from `content/places/<slug>/narration.<en|ar>.txt` (ElevenLabs connector,
      or the fallback `tools/narration/generate_narration.py`: dry run first, about $0.50 for all six).
- [ ] Upload them as an admin (dashboard → Storage → `place-audio`) to exactly
      `place-audio/<slug>/narration.<en|ar>.mp3` (`audio/mpeg`, under 10 MB).
- [ ] Re-run `supabase/content/20261202_focus_three_places.sql`; it sets `narration_url_*` only for files
      that exist, and the app then shows **Listen** on those places.
- [ ] **2 March:** Petra switches to summer hours. Update `opening_hours` for `petra` to 06:00–18:00 on all
      seven days (back to 06:30–17:00 on 2 October). The descriptions already mention both seasons.

## 10b. Six more places (2026-12-28)

- [x] Upload to Storage: the 18 photos of `art/place-images/<slug>/` to `place-images`, the six
      `art/models/<slug>/ar/*.usdz` to `ar-models` (`model/vnd.usdz+zip`), the 12 MP3s to
      `place-audio/<slug>/narration.<en|ar>.mp3`.
- [x] Once app build 17 is out: run `supabase/content/20261228_six_new_places.sql`, redeploy `ai-chat`,
      `ai-voice` and `ai-transcribe`.
- [ ] Run `tools/rag/ingest.py --yes` (42 new chunks) with a valid `OPENAI_API_KEY`.
- [ ] **Every spring:** check Souk Jara's dates and update `opening_hours.season`.

## 10b. Place photos and renamed image assets (2026-12-04)

- [ ] `supabase/migrations/20261204000900_rename_bundled_images.sql`: rewrites old asset names
      (`petra5`, `petra6`, `gate_for_petra`, `Siq`, `DeadSea`) in places / products / seller profiles.
      Run it before (or with) shipping the build that renamed the assets.
- [ ] Upload the nine JPEGs in `art/place-images/` as an admin (dashboard → Storage → `place-images`),
      at the top level of the bucket (no folders), so the object names are exactly:
      `petra-monastery.jpg`, `petra-royal-tombs.jpg`, `petra-siq.jpg`,
      `qusayr-amra-exterior.jpg`, `qusayr-amra-dome-zodiac.jpg`,
      `qusayr-amra-desert-view.jpg`, `qasr-kharana-exterior.jpg`,
      `qasr-kharana-courtyard.jpg`, `qasr-kharana-facade.jpg` (`image/jpeg`).
- [ ] Run `supabase/content/20261204_place_images.sql`. It aborts and names the missing files if any
      upload is missing. Check: `select slug, images[1] from public.places;`
- [ ] Credit the photographers in the app before release (`art/place-images/CREDITS.md`).

## 11. Make yourself admin

- [ ] Sign up in the app (or Dashboard → Authentication → Add user), then in the SQL editor:

```sql
update public.profiles set role = 'admin' where id = '<your user uuid>';
```

## 12. Xcode configuration

- [ ] Copy `Dalil/Config/Secrets.xcconfig.example` to `Dalil/Config/Secrets.xcconfig` (git-ignored) and set:

```
SUPABASE_URL = https:/$()/<ref>.supabase.co
SUPABASE_PUBLISHABLE_KEY = sb_publishable_...
```

  (`/$()/` stops xcconfig treating `//` as a comment.) Debug defaults to the local stack
  `http://127.0.0.1:54321`. Leaving `SUPABASE_URL` empty runs the app on in-memory sample data.
- [ ] Never put the service role key in the app.
- [ ] StoreKit purchases must pass `appAccountToken = <Supabase user id>`, or App Store notifications for
      purchases the app never posted cannot be matched to a user.

## 13. Sandbox purchase test (staging)

- [ ] Create a Sandbox tester in App Store Connect; sign in on a device (Settings → App Store → Sandbox Account).
- [ ] Buy a digital item; check `select * from public.entitlements;` has a row with `environment = 'Sandbox'`
      and the app shows it as owned.
- [ ] Refund it from the Sandbox (or wait for a subscription renewal) and check
      `select notification_type, outcome from private.app_store_notifications order by created_at desc;`
      shows `revoked` / `applied`, and the item is no longer owned.
- [ ] Check Edge Function logs for `Rejected StoreKit transaction` (verification problems with
      `@peculiar/x509` / `jose` on the Edge runtime are the main open risk).

## 14. Delete-account test (staging)

- [ ] As a test user: upload an avatar, create a post with an image, add to cart, place a `mock` order;
      as a test seller: have a `paid` slice.
- [ ] Delete the account from the app (`POST /functions/v1/delete-account` → 204).
- [ ] Check: Storage has nothing under `<uid>/` in any bucket; `auth.users` and `profiles` rows gone;
      the order still exists with `buyer_id` null and the address reduced to city + country; the
      seller's paid slice is cancelled with a refund recorded.

## 15. Real payment provider (later)

- [ ] When the business is registered: pick Tap / HyperPay / PayTabs, implement
      `supabase/functions/_shared/payments/<provider>.ts`, add it to `registry.ts`, add a migration widening
      `store_settings_payment_provider_check`, set its secrets.
- [ ] `update private.store_settings set payment_provider = '<id>';`
- [ ] Register the webhook URL `https://<ref>.supabase.co/functions/v1/payment-webhook/<id>`.
- [ ] Schedule `settle-refunds` every few minutes with pg_cron + pg_net, sending `X-Cron-Secret: <CRON_SECRET>`.
- [ ] Until then production stays `disabled`: checkout answers 503 ("coming soon"); browse, cart, seller
      hub and IAP keep working.

## 16. Decommission Vapor / Hetzner (when ready)

Only after the app release that uses Supabase is live and older app versions no longer need the old API:

- [ ] Export anything you want to keep from the old Postgres (users cannot be migrated with their
      passwords; they sign up again or use Apple / Google).
- [ ] Stop the Docker Compose stack on the server and keep a final backup (restic → R2) for a while.
- [ ] Delete the Hetzner server (and its snapshots / backups add-on), the `api.dalil` DNS records, the R2
      image bucket and its token, and the GitHub Actions image build, when nothing points at them.
- [x] Remove `API_BASE_URL`, the `server/` and `deploy/` folders and the API repositories from the repo (done 2026-12-01; the website moved to `website/`).
