# Dalil Edge Functions

Deno / TypeScript. Shared code lives in `_shared/`. Errors use the API.md §0 shape `{ error: true, code, reason }`.
Store SQL raises `PT<status>` with `hint` = API code, and `_shared/http.ts` maps it.

| Function | Route | JWT | Purpose |
|---|---|---|---|
| `checkout` | `POST /checkout` `{ shippingAddress?, idempotencyKey }` → 201 `{ order, payment }` | user | Runs `public.checkout()` (atomic), then creates the provider payment and stores its reference |
| `checkout` | `POST /checkout/orders/:id/confirm-payment` `{ providerReference? }` → `Order` | user | `mock` marks the order paid (`"fail"` = decline → order cancelled, 402) |
| `payment-webhook` | `POST /payment-webhook/:provider` → `{ received, duplicate }` | **none** (`verify_jwt = false`) | Provider signature on the raw body, then `store_apply_payment_event` (exactly once) |
| `settle-refunds` | `POST /settle-refunds` → summary | service role key or `X-Cron-Secret` | Refunds `required` slices through a real provider (mock refunds settle in SQL) |
| `apple-entitlements` | `POST /apple-entitlements` `{ signedTransaction }` → `[Entitlement]` | user | Verifies the StoreKit 2 JWS and grants via `store_grant_apple_entitlement` |
| `app-store-notifications` | `POST /app-store-notifications` `{ signedPayload }` | **none** (`verify_jwt = false`) | App Store Server Notifications v2: refunds / revocations / renewals |
| `ai-chat` | `POST /ai-chat` `{ message, conversationId?, placeId?, language?, actions?, actionsVersion?, voice? }` → `text/event-stream` (`meta`, `delta`…, `action`?, `done` \| `error`) | user | RAG travel guide: daily cap (`ai_chat_start`, 429 `rate_limited`), embeds the question, `match_knowledge_chunks`, OpenAI Responses API streamed back, stores the turn (`ai_chat_finish`). With `actions: true` it can also tell the app to open a place, its AR view or a screen, or a post or review draft (`actions.ts`); `voice: true` = the question was spoken and the reply is read aloud. See [`docs/AI_PLAN.md`](../../docs/AI_PLAN.md) |
| `ai-voice` | `POST /ai-voice` `{ text, language? }` → `audio/pcm;rate=24000` (raw PCM16 mono) | user | The oryx's voice: daily character allowance (`ai_voice_start`, 429 `rate_limited`), Arabic by a Jordanian ElevenLabs voice (`eleven_flash_v2_5`), English and any ElevenLabs failure by OpenAI Realtime (`gpt-realtime-2.1-mini`) used as text-to-speech over a WebSocket, audio streamed back, OpenAI tokens booked (`ai_voice_finish`). See [`docs/AI_PLAN.md`](../../docs/AI_PLAN.md) §11 |
| `ai-transcribe` | `POST /ai-transcribe?language=` body: WAV (≤ 30 s) → `{ text }` | user | The ears of the iPhone's oryx and the Apple Watch: daily listening allowance (`ai_transcribe_start`, 429 `rate_limited`), OpenAI `gpt-transcribe` with the place names as keywords. See [`docs/AI_PLAN.md`](../../docs/AI_PLAN.md) §12 |
| `watch-session` | `POST /watch-session` → `{ tokenHash, userId }` | user | One-time magic-link token the iPhone hands to its Apple Watch, which verifies it into its own session (no email sent). §12 |
| `delete-account` | `POST /delete-account` (no body) → 204 | user | `DELETE /me`: removes every Storage object under `<uid>/` in every bucket (recursive, paginated), then `auth.admin.deleteUser(uid)` (cascades + the Store `BEFORE DELETE` trigger on `profiles`), then a best-effort second Storage sweep |

`supabase/config.toml` declares every function: `verify_jwt = true` for `checkout`, `apple-entitlements`,
`delete-account`, `ai-chat`, `ai-voice`, `ai-transcribe` and `watch-session`; `verify_jwt = false` for `payment-webhook`, `app-store-notifications` (signed
payloads) and `settle-refunds` (it checks the service role key or `X-Cron-Secret` itself; the cron
header path carries no JWT).

### delete-account

- This is the only account-deletion path. The old `public.delete_my_account()` RPC (it deleted the
  account but left the user's files public) was revoked from clients in `20261120002010` and dropped
  in `20261120003000`.
- Order of work: Storage first, so a Storage failure (500 `internal`) leaves the account intact and
  the call can be retried. If `deleteUser` fails (for example the Store trigger raises), the files are
  already gone but the account and its data stay; the error is logged.
- The access token stays valid until it expires (15 min), so the function sweeps Storage again after
  the deletion. The app should sign out locally right after the 204.
- Responses are bodiless 204 on success; errors use `{ error: true, code, reason }` (401 without a
  valid session).

## Secrets

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected by Supabase.

| Secret | Used by | Value |
|---|---|---|
| `PAYMENT_WEBHOOK_SECRET` | `checkout`, `payment-webhook`, `settle-refunds` (when provider is `mock`) | ≥ 32 random bytes. The mock webhook signature is `X-Mock-Signature: hex(HMAC-SHA256(secret, raw body))` |
| `APPLE_BUNDLE_ID` | `apple-entitlements`, `app-store-notifications` | `com.eightbitbiss.Dalil` (the app's `PRODUCT_BUNDLE_IDENTIFIER`) |
| `APPLE_APP_APPLE_ID` | same | Numeric App Store app id. Without it only Sandbox transactions are accepted |
| `APPLE_ALLOW_XCODE_TRANSACTIONS` | same | `true` only for local development (unsigned Xcode `.storekit` transactions) |
| `DALIL_ENV` | all | `production` in production: refuses the `mock` provider and Xcode transactions |
| `CRON_SECRET` | `settle-refunds` | ≥ 32 random bytes, sent as `X-Cron-Secret` by the scheduler |
| `OPENAI_API_KEY` | `ai-chat`, `ai-voice`, `ai-transcribe` | OpenAI project key (set a monthly budget on the OpenAI project). Without it they answer 503 |
| `OPENAI_CHAT_MODEL` | `ai-chat` | optional, default `gpt-6-luna` |
| `OPENAI_EMBEDDING_MODEL` | `ai-chat` | optional, default `text-embedding-3-small`. Must match `tools/rag/ingest.py` and `vector(1536)` |
| `OPENAI_REASONING_EFFORT` | `ai-chat` | optional, default `none`; set to an empty string for a model without reasoning (e.g. `gpt-4.1-mini`) |
| `AI_DAILY_LIMIT` / `AI_MAX_OUTPUT_TOKENS` | `ai-chat` | optional, defaults `30` questions per user per day (Asia/Amman) / `600` |
| `OPENAI_VOICE_MODEL` / `OPENAI_VOICE` | `ai-voice` | optional, defaults `gpt-realtime-2.1-mini` / `marin` |
| `ELEVENLABS_API_KEY` | `ai-voice` | ElevenLabs key with Text to Speech access. Without it OpenAI speaks Arabic too, with a foreign accent |
| `ELEVENLABS_MODEL` / `ELEVENLABS_VOICE_AR` | `ai-voice` | optional, defaults `eleven_flash_v2_5` / Farah (`4wf10lgibMnboGJGCLrP`) |
| `AI_VOICE_DAILY_CHARS` | `ai-voice` | optional, default `8000` characters spoken per user per day (Asia/Amman), about 8–10 minutes of speech |
| `OPENAI_TRANSCRIBE_MODEL` | `ai-transcribe` | optional, default `gpt-transcribe` (older models such as `gpt-4o-mini-transcribe` get the names in the prompt instead) |
| `AI_TRANSCRIBE_DAILY_SECONDS` | `ai-transcribe` | optional, default `600` seconds of recordings per user per day (Asia/Amman) |

```bash
supabase secrets set APPLE_BUNDLE_ID=com.eightbitbiss.Dalil APPLE_APP_APPLE_ID=<id> DALIL_ENV=production CRON_SECRET=<random>
# config.toml carries verify_jwt per function, so a plain deploy is enough:
supabase functions deploy checkout apple-entitlements delete-account payment-webhook app-store-notifications settle-refunds ai-chat ai-voice ai-transcribe watch-session
```

## Payment providers

The active provider is `private.store_settings.payment_provider` (read through `store_config()`), so SQL
and functions always agree. `disabled` is the production default (checkout 503, webhooks 404);
the local seed sets `mock`. A real provider is one file in `_shared/payments/` implementing
`PaymentProvider`, one line in `registry.ts`, and a migration widening the `payment_provider` check.

## Wire shape

Plain PostgREST reads return snake_case columns; the store RPCs and these functions return API
camelCase JSON. That is deliberate and not changing: the iOS repositories map snake_case rows to
their DTOs.

## Tests

`deno test supabase/functions/ai-chat/` runs the offline unit tests of the AI chat helpers (SSE parsing,
emotion tag filter, language detection, context building). `deno check supabase/functions/ai-chat/index.ts`
type-checks it. (`deno check` on `_shared/apple.ts` reports 3 `Uint8Array` typing errors with Deno 2.9 /
TypeScript 6; they predate the AI chat.)

## Local run

`supabase start && supabase functions serve` (needs Docker and the Supabase CLI). The functions were
syntax-checked only; see `supabase/NOTES_STORE.md` for open risks.
