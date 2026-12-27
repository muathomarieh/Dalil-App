# AI chat, voice guide and AI agent

Status (2026-12-02): **phase A (AI chat with RAG) is built** and tested locally, but **not live yet**
(see §8). Phases B (agent tools) and C (polish) are still plans. The provider is **OpenAI** (Responses
API), not Anthropic as first planned.

Status (2026-12-08): **the voice guide (§11) is built** and tested locally (unit, Deno and SQL tests; the
simulator with the on-device voice). Not deployed: migration `20261208000100_ai_voice.sql` and the
`ai-voice` function still need to go live, and the wake word needs a real iPhone to try.

Status (2026-12-15): `ai-chat`, `ai-voice`, `ai-transcribe` and `watch-session` are **live** with their
migrations. **The Apple Watch app (§12) is built**: Explore plus the oryx voice guide, tested in the
watch simulator end to end against the live functions (recorded questions in English and Arabic,
OpenAI voice). Not tried on a real watch yet.

Status (2026-12-23): **the first agent actions (§9) are built and live** on `ai-chat`: open a place, open
a screen, draft a post, by text and by voice. The app side needs the next build; older builds and the
watch don't ask for actions, so nothing changes for them.

Status (2026-12-23, later): **the iPhone's oryx hears questions through `ai-transcribe`** (§11) and
`ai-voice` got pronunciation rules. Both functions are live; the app side needs the next build.

## 1. What we build

| Phase | Feature | Status | What the user gets |
|---|---|---|---|
| A | **AI chat** ("Ask the guide") | built | A Jordan travel guide that answers in Arabic or English, grounded in Dalil's own place guides (RAG), streamed while the oryx talks. Opened from the AI tab or from a place's Details screen (then focused on that place). |
| B | **AI agent** (§9) | first actions built | The same chat and voice guide, able to *do* things: open a place, open a screen, draft a post. Later: plan a day, add a product to the bag. Anything that changes data needs a tap to confirm. |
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
| `action` | `{ type, … }` (§9), only when the request has `actions: true` | `.action(_)`, performed once the reply is done |
| `done` | `{ conversationId, emotion }` | `.finished(emotion:)` |
| `error` | `{ error, code, reason }` | throws `DataError` (`AIChatMapper`) |

  Errors before the stream starts (bad input, 401, 429 daily limit) are the usual JSON error body.
  A stream that closes without `done` is `DataError.server`.

### Retrieval (RAG)

- `knowledge_chunks`: guide text split by `##` heading into ~450-token chunks (60-token overlap) plus one
  chunk per `places` row, embedded with `text-embedding-3-small` (1536 dims). Service role only.
- Per question: up to 5 chunks for the current place plus 4 general ones, at most 7, cosine similarity
  ≥ 0.2. The user's language comes first, filled with the other language.
- **Prompt:** the context (Dalil's own information) comes first and wins; questions it doesn't cover
  (all of Jordan, travel tips, food…) are answered from the model's general knowledge, saying so
  when unsure and never inventing exact prices or hours; reply in the question's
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
- Deno: `deno test supabase/functions/ai-chat/` (emotion tag stripping, SSE reading and writing, OpenAI stream parsing, language detection, chunk merging, context, agent actions).
- iOS: `DalilTests/AIChatTests.swift` (SSE parser, mapper, `SupabaseAIChatRepository` with
  `StubURLProtocol`, service, view model with a scripted service) and `AgentActionTests.swift` (§9).
- UI, against the live backend: `DalilUITests/AgentActionUITests.swift` asks by chat and by voice in the
  simulator and checks what opens (`testReviewDrafts` and the keyboard tests run on in-memory data and cost nothing). Skipped unless `TEST_RUNNER_DALIL_SHOTS_DIR`,
  `TEST_RUNNER_DALIL_TEST_EMAIL` and `TEST_RUNNER_DALIL_TEST_PASSWORD` are set; each run asks OpenAI 5
  questions.

## 8. Going live (owner steps)

1. Apply the migration `20261202001000_ai_chat_rag.sql` (enables pgvector).
2. `supabase secrets set OPENAI_API_KEY=…` (an OpenAI key with a monthly spend limit). Optional:
   `OPENAI_CHAT_MODEL`, `OPENAI_EMBEDDING_MODEL`, `OPENAI_REASONING_EFFORT`, `AI_DAILY_LIMIT`,
   `AI_MAX_OUTPUT_TOKENS`.
3. `supabase functions deploy ai-chat`.
4. Ingest: `SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… OPENAI_API_KEY=… python3 tools/rag/ingest.py`
   (dry run), then the same with `--yes`.

## 9. Phase B: agent actions

### Built

| Function (`actions.ts`) | What the app does | Limits |
|---|---|---|
| `open_place(place)` | Opens the place's page | Only places in the `places` table; for others the oryx says there is no page yet |
| `open_ar(place)` | Opens the place's AR view, over its page | Same places. The oryx hides in AR, so its voice stops there |
| `open_screen(screen)` | `home`, `community`, `profile`, `settings`, `emergency`, `report_problem` | Opening only: it never calls 911 or changes a setting |
| `draft_post(title, text, category, place)` | Opens the post editor filled in | The user edits and taps Post; nothing is saved before that |
| `ask_post_topic()` | Nothing: the oryx asks what the post should be about | Never reaches the app |
| `draft_review(place, rating, text)` | Opens the place's page and its review editor filled in | The user checks it and taps Save. Stars only when the user said a number; otherwise they pick them |
| `ask_review_details()` | Nothing: the oryx asks which place, or what they thought of it | Never reaches the app |

- **It opens and drafts, never more.** No function publishes, deletes, calls, signs out or touches the account.
- **Flow:** the app sends `actions: true` → the model may call one function → the server checks the
  arguments (`resolveAction`) and sends `event: action` → a second, short response confirms it in words →
  the app performs the action once the reply is done.
- The saved reply ends with a hidden `[App note: …]` recording the action, so "make it shorter" can
  rewrite the last draft. The app does not show it.
- A draft identical to the last one is refused (`repeatsDraft`): "publish it" must not reset the user's edits.
- A topic is enough for a draft; with no topic at all the model calls `ask_post_topic` and the oryx asks
  for one. (Asking for this in the prompt alone wasn't reliable: the model made topics up.)
- **Reviews** hold only what the user said: no facts, praise or stars of the oryx's own. If the user already has a
  review of the place, the editor opens it with the changes; "give it 4 stars" keeps the text.
- Review drafts need `actionsVersion: 2` in the request (`AgentAction.supportedVersion`). Builds 4 to 7 send
  only `actions: true` and can't open the review editor, so they are never offered it. `open_ar` (the AR view)
  needs version 3. A new action needs a new version.
- `voice: true` marks a spoken question. It adds `VOICE_RULES`: names and words may be misheard ("make a
  bust" is "make a post").
- Requests without `actions: true` (older builds, the watch) get the plain chat.
- An action costs a second response: about twice the tokens of a question, still about $0.001.

### Later (plan)

| Tool | Reads/writes | Confirmation |
|---|---|---|
| `search_places(query, category?)` | `rpc/search_places` | none |
| `get_place(id)` | `places` | none |
| `get_ar_experience(place_id)` | `ar_experiences` | none |
| `search_products(query, kind?)` | store catalog | none |
| `plan_itinerary(days, interests, start_place?)` | reads places, returns a plan | none (nothing saved) |
| `add_to_bag(product_id, quantity)` | cart | **app shows a confirm card** |

- Tools run in the Edge Function with a Supabase client built from the *user's* JWT, so RLS applies.
- Results the app can act on come back as structured blocks, rendered as cards ("Open Petra").
- Digital items stay IAP-only (Store rule): the agent may show them but never adds them to the bag.
- New SSE event `tool` (started/finished, short label); the oryx shows `thinking` (or a future
  `working` Rive state) while a tool runs.

## 10. Phase C (plan)

Saved conversations list (the tables already keep history), voice input, suggested prompts on the
empty state.

## 11. Voice guide (built)

A floating oryx over every screen that you talk to. It uses the same RAG chat as above, and its answers
are spoken.

### What the user gets

- **The floating oryx** (`Screens/VoiceAgent/`): a glass bubble with the Rive oryx, above the tab bar.
  Drag it anywhere; it snaps to the nearest side and remembers the spot (default: the end of the reading
  direction, so right in English and left in Arabic). Hidden on the AR screen and in the AI chat (which
  has its own oryx), and can be turned off in Settings → Voice Guide.
- **Talk:** tap the oryx → it listens (rings pulse, live captions) → a short silence sends the question →
  it thinks → it speaks while the answer appears in the caption panel → it rests. The next question needs
  a tap or the wake word again (it used to listen on by itself, and took people's talk for questions), and
  continues the conversation. Tap while it listens to send early; tap while it talks to interrupt (with
  headphones, the wake word interrupts too).
- **Wake word** (Settings → Voice Guide → "Hey Dalil", off by default): "يا دليل" / "Hey Dalil" works
  hands-free while the app is open. iOS never lets a third-party app listen in the background.
- **Place-aware:** on a place's Details screen, questions are about that place (`placeId`).
- First launch shows a one-time hello in the panel.

### How it works

```
VoiceAgentOverlay ─ VoiceAgentViewModel ─┬─ SpeechAnalyzerListener ─┐
                                          │   (on-device: wake word, live captions, fallback)
                                          │    └─ QuestionRecorder → SpeechRecognitionService → ai-transcribe
                                          ├─ AIChatService (ai-chat, same as §2)            ├─ VoiceAudioEngine
                                          └─ VoiceSpeaker ──────────────────────────────────┘  (one AVAudioEngine,
                                               ├─ SupabaseSpeechRepository → ai-voice           mic + player)
                                               └─ AVSpeechSynthesizer fallback
```

- **The question is understood on the server.** `QuestionRecorder` keeps the question's audio (16 kHz WAV,
  28 s at most) and `ai-transcribe` turns it into text, because Apple's recognizer misheard real questions
  ("Make a post" became "Make a bust", "mansaf" became "Men's health"). The recording is only sent when a
  question ends, and Dalil doesn't store it. If the server can't be reached, the device's words are used.
- **Quiet voices:** the end of a question is judged against the room's own noise (`VoiceActivityDetector`), and
  the recording is raised to a normal level before it is sent (`SpeechGain`, up to ×32).
- **The wake word and live captions stay on the device.** Apple's `SpeechAnalyzer` (`SpeechTranscriber`, else
  `DictationTranscriber`; the model downloads on first use) runs them, so nothing leaves the phone until a
  question is asked. `WakeWordMatcher` needs a greeting before
  the name ("يا دليل", "hey dalil", plus what the English recognizer makes of it, such as "Daliel" or
  "Dalo", but no everyday names such as "Daniel" or "Dalia"), so the oryx saying "Dalil" doesn't wake itself.
  It ignores the invisible direction mark that the Arabic recognizer puts before its first words.
- **A second recognizer listens for the wake word only** (`WakeWordRecognizer`, `secondTranscript`), because
  `SpeechTranscriber` can't be told which names to expect: an iPhone heard "Dalid" and "Delhi" in "Hey Dalil". It
  is the English `DictationTranscriber`, told to expect "Hey Dalil" and "Ya Dalil", so it catches "يا دليل" too, in
  either app language and without the Arabic model. It has a `SpeechAnalyzer` of its own that starts only once
  the main one works and downloads its model by itself, so if it fails or hangs, the main one goes on.
- **Speaking starts after the first sentence.** `SpeechChunker` cuts the streamed reply into sentences;
  `VoiceSpeaker` sends them to `ai-voice` one by one and plays each while it downloads.
- **`ai-voice` uses OpenAI Realtime as text-to-speech.** OpenAI's Speech API models (`gpt-4o-mini-tts`,
  `tts-1`) shut down on **2027-01-06**; the replacement is `gpt-realtime-2.1-mini` through the Realtime
  API. The function opens a short WebSocket session per piece (audio-only output, PCM 24 kHz,
  read-verbatim instructions) and streams the PCM back. The key stays on the server.
- **Pronunciation:** the instructions in `realtime.ts` list how to say Jordan's place names in Arabic and
  English. Add a name there when the oryx says one wrong.
- **Never silent:** if `ai-voice` fails (offline, daily limit, outage) the rest of the reply is spoken
  with the best installed on-device voice. The in-memory backend always uses the on-device voice.
- **No echo:** microphone and playback share one `AVAudioEngine` without voice processing (it made the
  microphone too quiet). On the loudspeaker the microphone is ignored while the oryx talks, so it doesn't hear
  itself; with headphones it keeps listening for the wake word.
- **One audio session:** the oryx and a place's narration share the app's `AVAudioSession` through
  `SharedAudioSession`, so a narration that starts or stops can't take the microphone away from the oryx.
  If the microphone falls silent anyway (iOS doesn't always say so), `VoiceAudioEngine` opens it again: at
  once when a question starts, otherwise after about 2 seconds.
- **The narrator isn't the user:** on the loudspeaker the microphone is also ignored while a narration plays
  (`SharedAudioSession.isNarrationHeard`). Playing one ends the oryx's turn, and asking the oryx pauses the
  narration (`voiceAgentNarration`). The wake word works again once the narration is paused or over.

### Cost and limits

- `gpt-realtime-2.1-mini` audio output is $20 per 1M tokens (text in $0.60), checked 2026-12-08:
  roughly **2–3 cents per minute of speech**.
- `AI_VOICE_DAILY_CHARS` (default 8000 characters, about 8–10 minutes of speech) per user per Amman
  day, counted in `ai_voice_start` before any OpenAI call. Over the limit, the app keeps speaking with
  the on-device voice. Questions still count against `AI_DAILY_LIMIT` (they go through `ai-chat`).
- Listening costs about $0.0045 per minute of audio and shares `AI_TRANSCRIBE_DAILY_SECONDS` (600 s per day)
  with the watch. Over the limit, the device's own words are used.

### Going live (owner steps)

1. Apply migration `20261208000100_ai_voice.sql`.
2. `supabase functions deploy ai-voice` (uses the same `OPENAI_API_KEY`).
3. Try on a real iPhone: the simulator's microphone is unreliable. Check that
   Arabic dictation works on the device (Settings → General → Keyboard → Dictation languages).

### Tests

- iOS `DalilTests/VoiceAgentTests.swift`: wake word, sentence chunking, PCM conversion,
  `SupabaseSpeechRepository` (StubURLProtocol), and the view model's turns with fake listener/speaker.
- Deno: `deno test supabase/functions/ai-voice/` (events, fake WebSocket, errors, timeout, abort).
- SQL: `supabase/tests/ai_voice_test.sql` (allowance, refusal, validation, grants).
- Simulator demo: `SIMCTL_CHILD_DALIL_DEMO_VOICE="When was Petra built?" xcrun simctl launch …` asks
  the oryx a question as if spoken.

## 12. Apple Watch app (built)

A watchOS app (`DalilWatch/`, target `DalilWatch`, embedded in the iPhone app) with the iPhone's main
screen and the voice guide. Nothing else of the app is on the watch.

### What the user gets

- **Explore:** search, the category chips and place cards (photo, name, city, rating), like Home. A
  place opens a short page: photo, rating, today's hours, price, description, key facts, a map and
  **Ask the oryx** (questions are then about that place).
- **The oryx** (top-right on Explore): tap → it listens at once → stops by itself after a pause (or tap
  to send) → "Got it…" → "Thinking…" → speaks the answer with the OpenAI voice while the words scroll
  under it → "Anything else?" for 5 s → rests. Tap while it talks to interrupt. Haptics mark start,
  send and errors. The Rive file doesn't run on watchOS, so the oryx is a set of stills of the same
  character (one per mood, two mouth frames while talking) captured from `dalil.riv`.
- **No sign-in on the watch:** it follows the iPhone's account (below). Browsing works signed out
  (places are public); the oryx says "Open Dalil on your iPhone to connect your watch" until then.

### How it works

```
WatchVoiceScreen ─ WatchVoiceViewModel ─┬─ SpeechRecorder (VoiceActivityDetector, 16 kHz WAV) ─┐
                                         ├─ SpeechRecognitionService → ai-transcribe            ├─ VoiceAudioEngine
                                         ├─ AIChatService → ai-chat (same as the iPhone)        │
                                         └─ VoiceSpeaker → ai-voice (same as the iPhone) ───────┘
```

- **Listening is on the server.** watchOS has no Speech framework, so the watch records the question
  (`SpeechRecorder`: voice-activity detection with an adaptive noise floor, 0.4 s pre-roll, ≤ 30 s) and
  `ai-transcribe` turns it into text with OpenAI `gpt-transcribe` (keywords for the place names, Arabic
  and English). Everything after that is the iPhone's code: the watch target compiles the shared model,
  data and voice files (Places, `ai-chat`, `ai-voice`, `VoiceSpeaker`) through target membership.
- **Sign-in through the iPhone** (`WatchConnectivityBridge` on the phone, `PhoneConnection` +
  `WatchAccount` on the watch): the watch reports who it is signed in as (`WatchLinkMessage`); when that
  differs from the phone, the phone calls `watch-session`, which makes a one-time magic-link token
  (`auth.admin.generateLink`, no email is sent). The watch verifies it (`verifyOTP(tokenHash:)`) and gets
  its **own** session and refresh token, so it keeps working away from the phone and the two never share
  a refresh token. Signing out (or switching accounts) on the phone does the same on the watch.

### Cost and limits

- `gpt-transcribe` costs about $0.0045 per minute of audio (2026-12-15); a question is a few seconds.
- `AI_TRANSCRIBE_DAILY_SECONDS` (default 600 s) per user per Amman day, counted in
  `ai_transcribe_start` before any OpenAI call. Answers count against the chat and voice limits as usual.

### Tests

- iOS `DalilTests/WatchTests.swift`: link messages and decisions, voice-activity detection, the WAV
  writer and loudness, `SpeechRecognitionService`, `SupabaseTranscriptionRepository`;
  `LocalizationTests` also checks the watch's InfoPlist catalog.
- Deno: `deno test supabase/functions/ai-transcribe/ supabase/functions/watch-session/`.
- SQL: `supabase/tests/ai_transcribe_test.sql`.
- Watch simulator (pair it with an iPhone simulator that is signed in; restart the phone after pairing,
  or WatchConnectivity reports it unpaired): `SIMCTL_CHILD_DALIL_DEMO_AUDIO=/path/question.wav` sends a
  recording through the whole pipeline (make one with
  `say -o q.wav --file-format=WAVE --data-format=LEI16@16000 "When was Petra built?"`);
  `SIMCTL_CHILD_DALIL_DEMO_VOICE="…"` skips the microphone and transcription; `DALIL_DEMO_SCREEN=voice`
  opens the oryx listening.
