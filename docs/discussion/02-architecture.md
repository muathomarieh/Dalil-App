# 2. Architecture and design

## System overview

```
┌──────────────── Apple devices ────────────────┐        ┌──────────────── Supabase (cloud) ───────────────┐
│ iPhone / iPad app (SwiftUI)                   │ HTTPS  │ Auth (JWT, Apple, Google, email)                │
│   ├─ Widgets extension (WidgetKit)            │──────▶ │ PostgREST API → PostgreSQL 17 (+ RLS)           │
│   └─ Apple Watch app (SwiftUI, watchOS)       │  TLS   │ Storage (images, audio, 3D models)              │
│ On-device: Core ML, Vision, Speech, ARKit     │        │ Edge Functions (Deno/TypeScript) ──▶ OpenAI API │
└───────────────────────────────────────────────┘        │ pg_cron (scheduled jobs), pgvector (AI search)  │
                                                         └─────────────────────────────────────────────────┘
```

- **Client:** native Swift apps for iOS, iPadOS and watchOS, plus a widget extension.
- **Backend as a Service:** Supabase provides the database, authentication, file storage and server
  functions. There is no custom server to run.
- **Third-party AI:** OpenAI is reached only through Dalil's server functions, never directly from
  the app, so the API key never leaves the server.

## App architecture: MVVM with services and repositories

The app follows **MVVM (Model–View–ViewModel)** with two more layers under the ViewModel. Calls
always go one direction:

```
View (SwiftUI) → ViewModel (@Observable) → Service (protocol) → Repository (protocol) → SupabaseClient → Supabase
```

| Layer | Responsibility | Must not |
|---|---|---|
| View | Layout, binding, forwarding user actions | Contain business logic or call services |
| ViewModel | Screen state (`isLoading`, `errorMessage`, data) and user intents | Know about JSON, URLs or the network |
| Service | Business rules: validation, combining repositories, upload-then-create | Build requests or decode JSON |
| Repository | One backend call per method, converting DTOs to models | Hold business rules or touch UI |
| SupabaseClient | Attaches the JWT, keeps and refreshes the session, HTTP | Know about the app's models |

**Why:** each layer can be tested and replaced on its own, the UI never depends on the backend,
and the backend could be changed by writing new repositories only. This already happened once: the
original Vapor (Swift) server was replaced by Supabase without rewriting the screens.

## Design patterns used

| Pattern | Where | Purpose |
|---|---|---|
| MVVM | Every screen (`Screens/<Name>/<Name>Screen.swift` + `ViewModel/`) | Separate UI from state and logic |
| Repository | `Data/Repositories/` | Hide where data comes from |
| Dependency Injection (constructor injection) | `App/AppContainer.swift` | No singletons. Easy testing with fakes |
| Composition Root | `AppContainer` builds every service once | One place wires the whole app |
| Protocol-oriented programming | Every service and repository has a protocol | Swap real, in-memory and preview versions |
| Factory | `AppContainer.make*ViewModel()`, `live()`, `inMemory()`, `preview()` | Create objects with their dependencies |
| DTO + Mapper | `Data/DTOs`, `Data/Mappers` | Wire format (snake_case JSON) never leaks into models |
| Strategy / Adapter | Payment providers (`_shared/payments/`), `AppStoreClientProtocol` (StoreKit or simulated) | Change behaviour without changing callers |
| Observer | `AsyncStream` for auth state, `@Observable` for UI state | React to changes without callbacks |
| Router (Coordinator-like) | `App/Router.swift` with an enum `Route` | Navigation in one place, deep links from widgets |
| Null Object / Test Double | `InMemory*` twin for every repository | Previews, tests and offline demo with no network |

## Dependency injection

`DalilApp` creates one `AppContainer`. The container decides, from configuration, which backend to use:

| Configuration | Data source |
|---|---|
| Supabase URL and publishable key set | Real `Supabase*` repositories and real StoreKit |
| Either one missing | `InMemory*` repositories over sample data, and a simulated App Store |

So a fresh checkout of the code runs completely offline on sample data. Tests and SwiftUI previews
never touch the network.

## Concurrency

- Swift structured concurrency: `async`/`await`, `Task`, task groups and `AsyncStream`. No completion-handler callbacks.
- Build settings: default actor isolation is `MainActor` and "approachable concurrency" is on.
  UI-facing classes run on the main actor. Network decoding runs off the main actor (DTOs are
  `nonisolated` and `Sendable`).
- Example: the emergency screen uses a task group with a 30-second timeout to get the first GPS
  fix. It fetches nearby hospitals with two parallel map searches and merges the results.

## "The backend owns the rules"

Counters, XP, levels, prices, stock, order status and entitlements are computed in PostgreSQL
(triggers, functions and row-level security) or in server functions. The app may check input early
to give fast feedback, but it never reads a value, changes it and writes it back. This prevents
cheating (for example, giving yourself XP) and race conditions (for example, two people buying
the last item).

## Error handling

- Repositories throw only one error type, `DataError` (`notFound`, `unauthorized`, `forbidden`,
  `conflict`, `validation`, `network`, `server`, `decoding`).
- PostgreSQL error codes (SQLSTATE), server-function error bodies and Auth errors are all mapped
  to it in one place (`SupabaseErrorMapper`).
- ViewModels turn errors into a user-facing `errorMessage`.

## Data flow example: asking the AI guide

1. The user types a question. `AIChatViewModel` calls `AIChatService`, which trims the text and limits it to 1,000 characters.
2. `SupabaseAIChatRepository` sends it to the `ai-chat` server function with the user's access token.
3. The function checks the daily limit, finds the most relevant guide passages (vector search) and
   calls OpenAI. It streams the answer back as Server-Sent Events.
4. The app shows the text as it arrives, and the Rive oryx animation talks, then shows an emotion.
5. The function saves the question, the answer and the token usage.

## Project structure

```
Dalil/                 repo root
├── Dalil/             iPhone/iPad app (App, Config, Models, Data, Services, Screens, Views, Utils, Resources)
├── DalilWatch/        Apple Watch app
├── DalilWidgets/      Widget extension
├── DalilTests/        Unit tests (Swift Testing)
├── DalilUITests/      UI tests (XCUITest)
├── supabase/          Migrations, seed data, Edge Functions, SQL tests
├── ml/                Landmark-recognition model: dataset, training, evaluation, export
├── tools/             RAG ingestion, narration scripts
├── content/           Guide text per place (Arabic, English) and its sources
├── docs/              Contract (API.md), database docs, AI plan, these pages
└── website/           Landing, privacy policy and terms pages
```
