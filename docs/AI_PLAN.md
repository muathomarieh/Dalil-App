# AI chat and AI agent: plan

Status: **plan only, nothing built yet** (2026-12-01). The chat screen (`Screens/AI/`) and the Rive oryx
(`OryxMascotView`, `Resources/dalil.riv`) already exist; replies are a placeholder in
`AIChatViewModel.reply(to:)`.

## 1. What we build

| Phase | Feature | What the user gets |
|---|---|---|
| A | **AI chat** ("Ask the oryx") | A Jordan travel guide that answers in Arabic or English and is grounded in Dalil's own places, AR experiences and store, not just general knowledge. Streams its answer while the oryx talks. |
| B | **AI agent** | The same chat, now able to *do* things through tools: plan a day or trip from real places, open a place, add a product to the bag, draft a community post. Anything that changes data needs a tap to confirm. |
| C | Polish | Saved conversations, voice input, suggested prompts on the empty state, the oryx reacting to what the agent is doing. |

## 2. Architecture

```
AIChatScreen ─ AIChatViewModel ─ AIServiceProtocol ─ AIRepositoryProtocol
                                                        │  SupabaseAIRepository (URLSession bytes, user JWT)
                                                        ▼
                         Supabase Edge Function `ai-chat` (Deno, @anthropic-ai/sdk)
                           ├─ Claude API  (key = Edge Function secret ANTHROPIC_API_KEY)
                           └─ tools run here with the caller's JWT → Postgres RLS applies
```

- **The API key never ships in the app.** Only the Edge Function holds `ANTHROPIC_API_KEY`.
- **Same layering as the rest of the app** (ARCHITECTURE.md): protocol + `InMemoryAIRepository` twin
  that returns canned streamed replies, so previews, tests and offline mode keep working.
- **Streaming:** the function returns Server-Sent Events. The app reads them with
  `URLSession.bytes(for:)` (supabase-swift's `functions.invoke` buffers the whole body, so it can't
  stream). Events we forward: `text` deltas, `tool` (started/finished, with a short label), `done`
  (usage), `error`.
- **Tools execute server-side** in the function using a Supabase client created with the *user's*
  JWT, so the model can only read and write what that user could through the app.

## 3. Models

| Use | Model | Settings |
|---|---|---|
| Chat (phase A) | `claude-opus-5-5` | `output_config.effort: "low"`; adaptive thinking is always on for this model |
| Agent (phase B) | `claude-opus-5-5` | `effort: "medium"`; tool use; `task_budget` to cap a long plan |

- Opus 5.5 is $4 / $20 per million input/output tokens (cache reads $0.20).
- **Cost decision for you:** if the bill matters more than answer quality, Claude Sonnet 5.5
  ($2 / $10) or Claude Haiku 5.5 ($0.10 / $0.50) can be swapped in with a single config value.
  Measure on real questions before switching.
- Handle `stop_reason: "refusal"` and send the server-side `fallbacks: "default"` option (beta
  `server-side-fallback-2026-07-01`), so a declined request is retried on a suitable model.
- No forced `tool_choice` (returns 400 on this model): use `auto`, `strict: true` tool schemas and
  steer from the system prompt.

## 4. Tools (phase B)

| Tool | Reads/writes | Confirmation |
|---|---|---|
| `search_places(query, category?)` | `rpc/search_places` | none |
| `get_place(id)` | `places` | none |
| `get_ar_experience(place_id)` | `ar_experiences` | none |
| `search_products(query, kind?)` | store catalog | none |
| `plan_itinerary(days, interests, start_place?)` | reads places, returns a structured plan | none (nothing saved) |
| `add_to_bag(product_id, quantity)` | cart | **app shows a confirm card** |
| `draft_post(title, text, hashtags, place_id?)` | nothing; opens AddPost pre-filled | user posts it |

- Results the app can act on (a place id, a plan, a product) come back as structured blocks, so the
  chat renders real cards ("Open Petra", "Add to bag") instead of plain links.
- Digital items stay IAP-only (Store rule): the agent may *show* them but never adds them to the bag.

## 5. Database (new migration when we build it)

- `ai_conversations (id, user_id, title, created_at, updated_at)` and `ai_messages (id,
  conversation_id, role, content jsonb, created_at)`, with RLS owner-only. Store the **full content
  blocks** the API returns and only ever append (thinking blocks become invalid if earlier turns are
  edited).
- `ai_usage (user_id, day, input_tokens, output_tokens, requests)` plus a daily per-user cap checked
  before each call, so the bill has a hard ceiling. Suggested start: 50 messages a day.
- Delete-account already cascades from `profiles`; the new tables reference `profiles` the same way.

## 6. Cost and caching

- **Prompt caching:** fixed system prompt (Dalil persona, Jordan facts, Store rule, safety) and a fixed
  tool list come first with `cache_control`, so repeated requests read them from cache. Nothing
  variable (dates, user name) goes in the system prompt; user context is sent as a message instead.
- Keep chat history short: send the last ~20 turns; enable compaction later if conversations grow.
- Log `usage` per request into `ai_usage`; review weekly.

## 7. The Rive oryx

`dalil.riv` already exposes `emotion` (idle, happy, sad, thinking, listening), `isTalking` and `wave`.
Mapping from the stream:

| Stream state | Oryx |
|---|---|
| User typing | `listening` (already done) |
| Request sent, nothing back yet / tool running | `thinking` |
| Text streaming | `isTalking = true` |
| Reply finished | `happy`, then `idle` after a few seconds |
| Error, refusal or limit reached | `sad` |
| Greeting / new chat | `wave` |

For phase B the model returns a mood with its final reply (a small structured field), replacing the
keyword guess in `AIChatViewModel.demoEmotion`. A new `working` state in the Rive file (e.g. the oryx
looking at a map) would make tool calls clearer; that's a design task in Rive, not code.

## 8. Before we start: owner steps

1. Create an Anthropic API key (console.anthropic.com) with a monthly spend limit.
2. Supabase → Edge Functions → Secrets: add `ANTHROPIC_API_KEY`.
3. Decide: model (Opus 5.5 vs a cheaper one), daily message cap, and whether chat is free or part of
   a paid tier.
4. Optional: a `working` animation state in `dalil.riv`.

## 9. Order of work

1. Phase A: migration (conversations, messages, usage) → `ai-chat` function with streaming and the
   usage cap → `AIRepository` + `InMemory` twin → wire `AIChatViewModel` and the oryx → tests.
2. Phase B: tools one at a time (read-only first), confirm cards for `add_to_bag` and `draft_post`.
3. Phase C: saved conversations list, voice input, suggested prompts.
