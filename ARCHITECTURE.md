# Dalil — App Architecture & Conventions

> Every new file and every refactor follows these rules. Database: [`docs/database/`](docs/database/README.md).
> Domain contract: [`docs/API.md`](docs/API.md). Backend: Supabase (`supabase/`); how the app maps onto it: [`supabase/NOTES_IOS.md`](supabase/NOTES_IOS.md).

---

## 1. Principles

1. **Layered, one direction:** `View → ViewModel → Service → Repository → SupabaseClient → Supabase (Postgres + RLS, Auth, Storage, Edge Functions)`. A layer only talks to the one directly below it.
2. **Protocol-first OOP:** every Service and Repository has a protocol. Concrete classes are `final` and implement exactly one protocol.
3. **Dependency injection, not singletons:** dependencies come in through `init`. No `static let shared` in our code (third-party SDK singletons are wrapped and injected once).
4. **Backend-agnostic models:** files in `Models/` import only `Foundation` (and `SwiftUI` only when a model needs `Color`). No DTOs, `URLSession` or SDK types leak into Models, ViewModels or Views.
5. **The backend enforces the rules:** integrity, permissions (RLS + column grants), counters (likes, XP, levels, achievements) live in Postgres and Edge Functions. The app may *pre-validate* for fast feedback (e.g. post length) but never does read-modify-write on shared state.
6. **In-memory for previews & tests:** every repository has an `InMemory*` twin. Previews and unit tests never touch the network.

---

## 2. Folder Structure

```
Dalil/                                  ← repo root
├── ARCHITECTURE.md
├── docs/                               ← API.md (contract), database/, STORE*.md, AI_PLAN.md
├── supabase/                           ← migrations, seeds, Edge Functions, NOTES_*.md (the backend)
├── website/                            ← public landing, privacy and terms pages
│
└── Dalil/                              ← app target (file-system synchronized group)
    ├── App/
    │   ├── DalilApp.swift              ← @main, builds AppContainer once
    │   ├── AppContainer.swift          ← composition root: wires dependencies, ViewModel factories
    │   ├── AppViewModel.swift          ← session + global app state
    │   └── Router.swift
    │
    ├── Config/
    │   ├── AppConfig.swift             ← reads SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY / GOOGLE_CLIENT_ID from Info.plist
    │   ├── Debug.xcconfig              ← committed, no secrets (SUPABASE_URL = local stack, key empty)
    │   ├── Release.xcconfig            ← committed, no secrets
    │   └── Secrets.xcconfig.example    ← copy to Secrets.xcconfig (git-ignored) for local values
    │
    ├── Models/                         ← pure domain models (Place, Post, UserModel, Page…)
    │
    ├── Data/                           ← everything that knows about the backend / JSON
    │   ├── DataError.swift             ← the only error type thrown upward
    │   ├── Supabase/
    │   │   ├── SupabaseClientFactory.swift ← builds the one SupabaseClient (Keychain session, coders)
    │   │   ├── SupabaseErrorMapper.swift   ← PostgrestError / FunctionsError / AuthError → DataError
    │   │   ├── StorageMedia.swift          ← storage path ⇄ public URL, StorageBucket
    │   │   └── KeysetCursor.swift          ← opaque base64url cursors, KeysetPage, PostgresTimestamp
    │   ├── Network/
    │   │   ├── APIError.swift          ← Edge Function { error, code, reason } / SQL PT<status> → DataError
    │   │   └── JSONCoding.swift        ← camelCase, ISO-8601 (fractional seconds optional)
    │   ├── DTOs/                       ← snake_case row DTOs (+ camelCase RPC / function JSON)
    │   ├── Mappers/                    ← DTO ⇄ Model (`row.toDomain(media:)`, `RowDTO(model, media:)`)
    │   └── Repositories/
    │       ├── Protocols/              ← AuthRepositoryProtocol, UserRepositoryProtocol, PostRepositoryProtocol…
    │       ├── Supabase/               ← SupabaseAuthRepository, SupabaseUserRepository, SupabasePostRepository…
    │       └── InMemory/               ← InMemoryStore + InMemory*Repository + SampleData
    │
    ├── Services/                       ← business logic, backend-agnostic
    │   ├── Protocols/                  ← AuthServiceProtocol, UserServiceProtocol…
    │   ├── Auth/                       ← RemoteAuthService, InMemoryAuthService, AuthNonce, AuthStateBroadcaster
    │   ├── AR/
    │   ├── UserService.swift
    │   └── Services.swift              ← PlaceService, PostService, AchievementService
    │
    ├── Screens/                        ← one folder per screen
    │   ├── Home/
    │   │   ├── HomeExplorerScreen.swift
    │   │   ├── ViewModel/
    │   │   │   └── HomeViewModel.swift
    │   │   └── Views/                  ← views used ONLY by Home
    │   ├── Details/  Authentication/  Community/  Profile/  Settings/
    │   ├── AI/  AddPost/  Store/  Main/  Root/  Welcome/  ARExperience/
    │   └── …
    │
    ├── Views/                          ← views shared by 2+ screens
    │   ├── General/  ButtonsStyles/  AppTextField/  AITextField/
    │
    ├── Utils/                          ← extensions & helpers
    ├── Resources/                      ← Assets, Localizable, fonts
    │
    └── Preview/
        └── PreviewContainer.swift      ← AppContainer.preview() + `.previewEnvironment()`

DalilTests/                             ← Swift Testing; Support/ has StubURLProtocol, auth fakes + row fixtures
```

### Screen rules

| Rule | Example |
|---|---|
| Every screen has its own folder under `Screens/` | `Screens/Community/` |
| The screen file sits at the folder root, named `<Name>Screen.swift` | `CommunityScreen.swift` |
| Views used **only** by that screen go in `<Screen>/Views/` | `Community/Views/FlippableCardView.swift` |
| The screen's ViewModel goes in `<Screen>/ViewModel/` | `Home/ViewModel/HomeViewModel.swift` |
| A view used by **2+ screens** moves to `Views/` — into `Views/General/` if it's small/generic, or its own group folder (`Views/AppTextField/`) if it has helpers | `Views/General/GlassCard.swift` |
| When a screen-local view starts being reused elsewhere, **move it** to `Views/` in the same change | — |
| One main type per file; file name = type name | `CityCard.swift` → `struct CityCard` |

---

## 3. Dependency Injection

### Composition root

`DalilApp` creates **one** `AppContainer`. Nothing else constructs services or repositories.

```swift
@main
struct DalilApp: App {
  @State private var container = AppContainer.live(config: .current)

  var body: some Scene {
    WindowGroup { RootScreen(container: container) }
  }
}
```

`AppContainer` (`@MainActor @Observable final class`) exposes services as protocols and ViewModel factories:

| Factory | Wiring |
|---|---|
| `live(config:)` | `supabase(client:…)`: one `SupabaseClient` + `Supabase*Repository` + `StoreKitClient` when `config.supabase` (URL **and** publishable key) is set; **falls back to `inMemory()`** when it isn't |
| `supabase(client:projectURL:…)` | Everything over one injected `SupabaseClient` (the app: Keychain session; integration tests: in-memory session) |
| `inMemory()` / `inMemory(store:)` | `InMemory*Repository` over one shared `InMemoryStore`, signed out |
| `preview()` | `inMemory` with the sample traveler signed in |

These are factories, not singletons — they return a new instance and hold no global state.

### How screens get their ViewModel

```swift
struct HomeExplorerScreen: View {
  @State private var homeViewModel: HomeViewModel
  init(viewModel: HomeViewModel) { _homeViewModel = State(initialValue: viewModel) }
}

// parent:
@Environment(AppContainer.self) private var container
HomeExplorerScreen(viewModel: container.makeHomeViewModel())
```

- `RootScreen` creates `AppViewModel` from the container and places `.environment(appViewModel)` and `.environment(container)` once.
- Screen-scoped ViewModels are created by the parent via a container factory and passed in `init`.
- **Banned:** `DependencyContainer.shared` (removed), `SupabaseClient`/`URLSession` in a View, ViewModel or Service, creating a Service inside a ViewModel. Only `AppContainer` builds the client.

### Previews & tests

```swift
#Preview { HomeExplorerScreen(viewModel: PreviewContainer.make().makeHomeViewModel()) }
#Preview { ProfileScreen().previewEnvironment() }   // injects container + AppViewModel
```

Tests build services directly over `InMemoryStore`, or `Supabase*` repositories over a `SupabaseClient` with a `StubURLProtocol` session (`SupabaseRepositoryTests`).

---

## 4. Layer Responsibilities

| Layer | Knows about | Does | Must NOT |
|---|---|---|---|
| **View** | ViewModel, shared Views | Layout, binding, user events → ViewModel | Call services, hold business logic |
| **ViewModel** (`@MainActor @Observable final class`) | Service protocols, Models | Screen state (`isLoading`, `errorMessage`, data), user intents | Touch DTOs, endpoints, networking |
| **Service** (`final class`) | Repository protocols, Models | Business rules (validation, combining repos, upload-then-create) | Build requests, decode JSON |
| **Repository** (`final class`) | `SupabaseClient`, DTOs, Mappers, `StorageMedia` | One call (or one parallel group) per method, DTO ⇄ Model, keyset cursors, `withDataErrors { }` | Contain business rules, touch UI |
| **SupabaseClient** (supabase-swift) | URLSession, Keychain | JWT on every request, session persistence + refresh, PostgREST / Storage / Functions | Know about domain models |

Auth follows the same chain: `RemoteAuthService` (restore at launch, offline cache, sign-in completion, `set_user_type`) → `AuthRepositoryProtocol` → `SupabaseAuthRepository` → Supabase Auth. Tokens never leave supabase-swift; `AuthSession` carries only the user.

### Concurrency
- Build setting: default actor isolation = `MainActor`. ViewModels, Services and Repositories are main-actor; supabase-swift runs requests and JSON decoding off the main actor (hence `nonisolated` DTOs).
- Models and DTOs are `nonisolated struct … : Sendable`. Protocols are `Sendable`; all repository/service methods are `async throws`.
- Long-lived state is an `AsyncStream` (e.g. `authStateChanges`, `AuthRepositoryProtocol.sessionEnded()`), never callbacks. Token refresh is supabase-swift's (single-flight inside its session manager).

```swift
protocol AuthServiceProtocol: Sendable {
  var authStateChanges: AsyncStream<AuthSession?> { get }
  func signInWithEmail(email: String, password: String) async throws -> UserModel
  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel
  func signInWithApple(identityToken: String, nonce: String?, displayName: String?, userType: UserType?) async throws -> UserModel
  func signInWithGoogle(_ credential: GoogleCredential, nonce: String?, userType: UserType?) async throws -> UserModel
  func signOut() async throws
  func deleteAccount() async throws
}
```

---

## 5. Data Layer Rules

### 5.1 Contract first
- `docs/API.md` is the domain contract; `supabase/migrations` implement it. Change the contract and the migration first, then the app (`supabase/NOTES_IOS.md` maps every repository method to its table / RPC / function).
- Row DTOs mirror the table / view / RPC row exactly: snake_case via `CodingKeys`, a `static let columns` select list (never `*` on `profiles`: `role` isn't granted), timestamps kept as `String` (keyset cursors need the exact microseconds; mappers parse them with `PostgresTimestamp`). RPCs and Edge Functions that return API camelCase JSON (`my_order`, `seller_orders`, `checkout`, …) reuse camelCase DTOs. Enum-like fields are decoded as `String` and mapped with a safe fallback.
- `DalilTests/ContractTests` checks that every selected column exists in the migrations.

### 5.2 Errors
- Repositories throw only `DataError`: `notFound`, `unauthorized`, `forbidden`, `conflict`, `validation(reason:)`, `network`, `server`, `decoding`. `CancellationError` passes through. Every call is wrapped in `withDataErrors { }`.
- Mapping (`SupabaseErrorMapper`): Store SQL `PT<status>` + `hint` = API code; core SQLSTATEs (`22023`/`23514`/`23503` → validation, `P0002`/`PGRST116` → not found, `42501` → forbidden or unauthorized, `23505` → conflict); Edge Functions' `{ error, code, reason }` body; Auth error codes (`invalid_credentials`, `refresh_token_not_found` → unauthorized, `email_exists` → conflict). `validation(reason:)` carries the backend's message for display.
- Services may translate to a domain error with a better message (`AuthError.invalidCredentials`, `.emailConfirmationRequired`).

### 5.3 Auth & session
- supabase-swift owns the session: access + refresh token in the Keychain (`KeychainLocalStorage`), refreshed before expiry, attached to every PostgREST / Storage / Functions request (the publishable key when signed out).
- Email/password: `signUp` with `data = { displayName, userType }` (the `handle_new_user` trigger builds the profile); confirmations are on, so sign-up without a session throws `AuthError.emailConfirmationRequired`.
- Apple / Google: native SDKs, then `signInWithIdToken`. The request carries `sha256(nonce)` and Supabase gets the raw `AuthNonce`. A first sign-in that picked Business calls `rpc/set_user_type`; Apple's one-time name goes to `profiles.display_name`.
- Launch restore (`RemoteAuthService`): only `.unauthorized` (rejected refresh) signs out. Otherwise the session stays, the last profile (`FileSessionUserCache`) is shown as an offline session, and the restore retries with backoff and when the scene becomes active. A session the backend ends (`signedOut` / `userDeleted` events) signs the user out.
- Account deletion: the `delete-account` Edge Function (Storage files, then `auth.admin.deleteUser`; SQL cascades settle the Store).

### 5.4 Lists & uploads
- Every list is paginated: `Page<T> { items, nextCursor }`. Repositories request one probe row more than the page (`KeysetPage`) and wrap the last row's keyset values into an opaque base64url `nextCursor` (`KeysetCursor`); ViewModels only pass it back. `seller_orders` keeps the RPC's own cursor.
- Images upload straight to Storage (`UploadRepositoryProtocol` → `<bucket>/<auth.uid()>/<uuid>.<ext>`, max 10 MB, buckets `avatars` / `post-images` / `product-images`). Rows store the **path**; `StorageMedia` turns paths into public URLs when reading and public URLs back into paths when writing. Asset-catalog names and absolute URLs pass through untouched.
- Counters (likes) come back from the backend (`like_post` → `PostLikeState`); never increment locally and write back.

### 5.5 Config & secrets
- `Config/*.xcconfig` → `Info.plist` (`$(SUPABASE_URL)`, `$(SUPABASE_PUBLISHABLE_KEY)`) → `AppConfig.supabase`. In xcconfig, `//` starts a comment, so URLs are written `http:/$()/127.0.0.1:54321`.
- `Debug.xcconfig` / `Release.xcconfig` are committed and contain no secrets; local values go in git-ignored `Secrets.xcconfig` (see `.example`). URL or key empty → the app runs fully in memory.
- Plain HTTP is allowed **only** for `localhost` / `127.0.0.1` and **only** in Debug (ATS exception inside `#ifdef DALIL_ALLOW_LOCALHOST_HTTP` in `Info.plist`, preprocessed per configuration). Edit that block as text — Xcode's plist editor drops `#ifdef` lines.
- The app ships only the publishable (anon) key. Never the service_role key, JWT secret, storage or payment keys; RLS decides what the anon/authenticated roles may do.

### 5.6 Store (API.md §7)
Commerce has its own models (`Models/Commerce/`), DTOs (`CommerceDTOs.swift` camelCase RPC / function JSON, `StoreRowDTOs.swift` rows), repository protocols and `Supabase`/`InMemory` implementations, wired through `AppContainer` like everything else. Checkout and payment confirmation go through the `checkout` Edge Function; StoreKit purchases send `appAccountToken` = the Supabase user id and post the signed transaction to `apple-entitlements`.

---

## 6. Naming & Style

- Screens: `<Name>Screen` · ViewModels: `<Name>ViewModel` · Protocols: `<Name>Protocol` · Implementations: `Supabase<Name>Repository`, `InMemory<Name>Repository` · Wire types: `<Name>RowDTO` (table rows), `<Name>ParamsDTO` (RPC bodies), `<Name>DTO` / `<Name>RequestDTO` (camelCase JSON).
- Classes are `final` unless designed for inheritance.
- `// MARK: -` sections: Properties, Dependencies, Init, Body / Actions, Helpers (matches current code).
- 2-space indentation. No force unwraps in production paths.
- Errors are shown via the ViewModel's `errorMessage`; no `print` for user-facing failures.

Small cleanups still open: typo `QuikAccessView` → `QuickAccessView`, leftover `CPGAA` file headers.
