# AI chat and AI agent

Status (2026-12-02): **phase A (AI chat with RAG) is built** and tested locally, but **not live yet**
(see §8). Phases B (agent tools) and C (polish) are still plans. The provider is **OpenAI** (Responses
API), not Anthropic as first planned.

## 1. What we build

| Phase | Feature | Status | What the user gets |
|---|---|---|---|
| A | **AI chat** ("Ask the guide") | built | A Jordan travel guide that answers in Arabic or English, grounded in Dalil's own place guides (RAG), streamed while the oryx talks. Opened from the AI tab or from a place's Details screen (then focused on that place). |
| B | **AI agent** | plan | The same chat, able to *do* things through tools: plan a day, open a place, add a product to the bag, draft a post. Anything that changes data needs a tap to confirm. |
| C | Polish | plan | Saved conversations list, voice input, suggested prompts, the oryx reacting to tool calls. |

## 2. Architecture

```
AIChatScreen ─ AIChatViewModel ─ AIChatServiceProtocol ─ AIChatRepositoryProtocol
                                   (AIChatService:         ├─ SupabaseAIChatRepository (URLSession.bytes, user JWT, SSE)
                                    trims, ≤ 1000 chars)   └─ InMemoryAIChatRepository (answers from SampleData, offline/previews/tests)
                                                             │
                                                             ▼
                        Edge Function `ai-chat` (supabase/functions/ai-chat, verify_jwt = true)
                          1. rpc ai_chat_start        → daily cap, conversation, store question, last 10 messages
                          2. OpenAI embeddings         → rpc match_knowledge_chunks (pgvector, HNSW cosine)
                          3. OpenAI Responses API (stream) with the grounded prompt + context + history
                          4. rpc ai_chat_finish       → store reply, add tokens to today's usage
```

- **The API key never ships in the app.** Only the Edge Function holds `OPENAI_API_KEY`. The app sends
  the publishable key plus the signed-in user's access token.
- **Streaming:** the function answers with Server-Sent Events. The app reads them with
  `URLSession.bytes(for:)` (supabase-swift's `functions.invoke` buffers the whole body) and parses them
  with `Data/Network/ServerSentEvents.swift`.

| SSE event | Data | App event (`AIChatEvent`) |
|---|---|---|
| `meta` | `{ conversationId }` | `.started(conversationId:)`, sent back for follow-ups |
| `delta` | `{ text }` | `.text(_)` |
| `done` | `{ conversationId, emotion }` | `.finished(emotion:)` |
| `error` | `{ error, code, reason }` | throws `DataError` (`AIChatMapper`) |

  Errors before the stream starts (bad input, 401, 429 daily limit) are the usual JSON error body.
  A stream that closes without `done` is `DataError.server`.

### Retrieval (RAG)

- `knowledge_chunks`: guide text split by `##` heading into ~450-token chunks (60-token overlap) plus one
  chunk per `places` row, embedded with `text-embedding-3-small` (1536 dims). Service role only.
- Per question: up to 5 chunks for the current place plus 4 general ones, at most 7, cosine similarity
  ≥ 0.2. The user's language comes first, filled with the other language.
- **Prompt:** answer only from the context, otherwise say "I don't know"; reply in the question's
  language; short, friendly tour-guide tone; name the place. The model ends with a tag such as
  `<<emotion:happy>>`, which the function strips from the text (even when split across deltas) and
  sends in `done`.
- **Ingestion:** `tools/rag/ingest.py` reads `content/places/<slug>/<lang>.md` and the `places` table.
  Dry run by default; `--yes` embeds only new chunks (by content hash), deletes chunks that disappeared
  and logs each paid call to `ai-usage-log.csv`.

## 3. Models and cost

| Use | Model (env var) | Price per 1M tokens |
|---|---|---|
| Chat | `gpt-6-luna` (`OPENAI_CHAT_MODEL`), reasoning effort `none` (`OPENAI_REASONING_EFFORT`, empty for models without reasoning) | $0.10 in / $0.01 cached / $0.50 out |
| Embeddings | `text-embedding-3-small` (`OPENAI_EMBEDDING_MODEL`) | $0.02 |

- Cheaper or stronger alternatives: `gpt-5-nano` ($0.05 / $0.40), `gpt-5.4-mini` ($0.75 / $4.50).
  Prices from the OpenAI pricing page, checked 2026-12-02.
- One message is about 3.6k input and 200 output tokens: roughly **$0.0005** (about 2,000 messages per
  $1). Ingesting 3 places in 2 languages is about 15–20k tokens, **under $0.001**.
- `AI_MAX_OUTPUT_TOKENS` (default 600) caps each reply.

## 4. Limits and usage

- **Daily cap:** `AI_DAILY_LIMIT` questions per user per day (default **30**). Days follow
  **Asia/Amman** time, so the cap resets at midnight in Jordan.
- `ai_chat_start` counts the request **before** any OpenAI call and fails with `rate_limited` (429)
  when the cap is used up; the app shows the server's message and a sad oryx.
- **Known trade-off:** a request still counts if OpenAI then fails (accepted for now; it keeps the
  ceiling hard and the code simple).
- `ai_chat_finish` adds the tokens to the usage row of the day the reply ends.

## 5. Database

Migration `supabase/migrations/20261202001000_ai_chat_rag.sql` (details in
[`database/TABLES.md`](database/TABLES.md) and [`database/FUNCTIONS.md`](database/FUNCTIONS.md)):

- `vector` extension in the `extensions` schema; `knowledge_chunks` (RLS on, no client grants).
- `ai_conversations`, `ai_messages`, `ai_usage`: owners read their rows and may delete their
  conversations; every write goes through `ai_chat_start` / `ai_chat_finish` (service role only).
- `match_knowledge_chunks` (service role only).
- Delete-account cascades through `profiles`.

## 6. The Rive oryx

| Chat state | Oryx |
|---|---|
| User typing | `listening` |
| Question sent, nothing back yet | `thinking` |
| Text streaming | `isTalking = true` (for about the time it takes to read the reply) |
| Reply finished | the `done` emotion (usually `happy`), then `idle` after ~3 s |
| Error, empty reply or limit reached | `sad` |
| Greeting / new chat | `wave` |

Leaving the screen cancels the reply (and the HTTP request); text already received stays.

## 7. Tests

- SQL: `supabase/tests/ai_chat_test.sql` (RLS, cap, Amman day, history, `match_knowledge_chunks`).
- Deno: `deno test supabase/functions/ai-chat/` (emotion tag stripping, SSE reading and writing, OpenAI stream parsing, language detection, chunk merging, context).
- iOS: `DalilTests/AIChatTests.swift` (SSE parser, mapper, `SupabaseAIChatRepository` with
  `StubURLProtocol`, service, view model with a scripted service).

## 8. Going live (owner steps)

1. Apply the migration `20261202001000_ai_chat_rag.sql` (enables pgvector).
2. `supabase secrets set OPENAI_API_KEY=…` (an OpenAI key with a monthly spend limit). Optional:
   `OPENAI_CHAT_MODEL`, `OPENAI_EMBEDDING_MODEL`, `OPENAI_REASONING_EFFORT`, `AI_DAILY_LIMIT`,
   `AI_MAX_OUTPUT_TOKENS`.
3. `supabase functions deploy ai-chat`.
4. Ingest: `SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… OPENAI_API_KEY=… python3 tools/rag/ingest.py`
   (dry run), then the same with `--yes`.

## 9. Phase B: agent tools (plan)

| Tool | Reads/writes | Confirmation |
|---|---|---|
| `search_places(query, category?)` | `rpc/search_places` | none |
| `get_place(id)` | `places` | none |
| `get_ar_experience(place_id)` | `ar_experiences` | none |
| `search_products(query, kind?)` | store catalog | none |
| `plan_itinerary(days, interests, start_place?)` | reads places, returns a plan | none (nothing saved) |
| `add_to_bag(product_id, quantity)` | cart | **app shows a confirm card** |
| `draft_post(title, text, hashtags, place_id?)` | nothing; opens AddPost pre-filled | user posts it |

- Tools run in the Edge Function with a Supabase client built from the *user's* JWT, so RLS applies.
- Results the app can act on come back as structured blocks, rendered as cards ("Open Petra").
- Digital items stay IAP-only (Store rule): the agent may show them but never adds them to the bag.
- New SSE event `tool` (started/finished, short label); the oryx shows `thinking` (or a future
  `working` Rive state) while a tool runs.

## 10. Phase C (plan)

Saved conversations list (the tables already keep history), voice input, suggested prompts on the
empty state.
