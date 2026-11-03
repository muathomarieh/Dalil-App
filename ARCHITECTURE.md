# Dalil — App Architecture & Conventions

> Every new file and every refactor follows these rules. Backend decisions: [`docs/PLAN.md`](docs/PLAN.md).
> Wire contract (binding for app and server): [`docs/API.md`](docs/API.md).

---

## 1. Principles

1. **Layered, one direction:** `View → ViewModel → Service → Repository → APIClient → our server (Vapor + Postgres)`. A layer only talks to the one directly below it.
2. **Protocol-first OOP:** every Service and Repository has a protocol. Concrete classes are `final` and implement exactly one protocol.
3. **Dependency injection, not singletons:** dependencies come in through `init`. No `static let shared` in our code (third-party SDK singletons are wrapped and injected once).
4. **Backend-agnostic models:** files in `Models/` import only `Foundation` (and `SwiftUI` only when a model needs `Color`). No DTOs, `URLSession` or SDK types leak into Models, ViewModels or Views.
5. **The server enforces the rules:** integrity, permissions, counters (likes, XP, levels, achievements) live on the server and in Postgres. The app may *pre-validate* for fast feedback (e.g. post length) but never does read-modify-write on shared state.
6. **In-memory for previews & tests:** every repository has an `InMemory*` twin. Previews and unit tests never touch the network.

---

## 2. Folder Structure

```
Dalil/                                  ← repo root
├── ARCHITECTURE.md
├── docs/                               ← PLAN.md, API.md (contract)
├── server/                             ← Vapor backend, NOT in the Xcode target
│
└── Dalil/                              ← app target (file-system synchronized group)
    ├── App/
    │   ├── DalilApp.swift              ← @main, builds AppContainer once
    │   ├── AppContainer.swift          ← composition root: wires dependencies, ViewModel factories
    │   ├── AppViewModel.swift          ← session + global app state
    │   └── Router.swift
    │
    ├── Config/
    │   ├── AppConfig.swift             ← reads API_BASE_URL / GOOGLE_CLIENT_ID from Info.plist
    │   ├── Debug.xcconfig              ← committed, no secrets (API_BASE_URL = localhost)
    │   ├── Release.xcconfig            ← committed, no secrets
    │   └── Secrets.xcconfig.example    ← copy to Secrets.xcconfig (git-ignored) for local values
    │
    ├── Models/                         ← pure domain models (Place, Post, UserModel, Page…)
    │
    ├── Data/                           ← everything that knows about HTTP / JSON
    │   ├── DataError.swift             ← the only error type thrown upward
    │   ├── Network/
    │   │   ├── APIClient.swift         ← URLSession, bearer token, 401 → refresh → retry once
    │   │   ├── TokenRefresher.swift    ← actor: single-flight refresh
    │   │   ├── TokenStore.swift        ← TokenStore protocol, KeychainTokenStore, InMemoryTokenStore
    │   │   ├── Endpoint.swift          ← Endpoint<Response> description type
    │   │   ├── APIEndpoints.swift      ← one namespace per API.md section
    │   │   ├── APIError.swift          ← server { error, code, reason } → DataError
    │   │   └── JSONCoding.swift        ← camelCase, ISO-8601 (fractional seconds optional)
    │   ├── DTOs/                       ← Codable wire types, mirror API.md exactly
    │   ├── Mappers/                    ← DTO ⇄ Model (`dto.toDomain()`, `RequestDTO(model)`)
    │   └── Repositories/
    │       ├── Protocols/              ← UserRepositoryProtocol, PostRepositoryProtocol…
    │       ├── API/                    ← APIUserRepository, APIPostRepository…
    │       └── InMemory/               ← InMemoryStore + InMemory*Repository + SampleData
    │
    ├── Services/                       ← business logic, backend-agnostic
    │   ├── Protocols/                  ← AuthServiceProtocol, UserServiceProtocol…
    │   ├── Auth/                       ← APIAuthService, InMemoryAuthService, AuthStateBroadcaster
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

DalilTests/                             ← Swift Testing; Support/ has StubURLProtocol + JSON fixtures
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
| `live(config:)` | `APIClient` + `KeychainTokenStore` + `API*Repository` when `config.apiBaseURL` is set; **falls back to `inMemory()`** when it isn't (app runs before the server is deployed) |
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
- **Banned:** `DependencyContainer.shared` (removed), `APIClient`/`URLSession` in a View or ViewModel, creating a Service inside a ViewModel.

### Previews & tests

```swift
#Preview { HomeExplorerScreen(viewModel: PreviewContainer.make().makeHomeViewModel()) }
#Preview { ProfileScreen().previewEnvironment() }   // injects container + AppViewModel
```

Tests build services directly over `InMemoryStore`, or an `APIClient` with a `StubURLProtocol` session.

---

## 4. Layer Responsibilities

| Layer | Knows about | Does | Must NOT |
|---|---|---|---|
| **View** | ViewModel, shared Views | Layout, binding, user events → ViewModel | Call services, hold business logic |
| **ViewModel** (`@MainActor @Observable final class`) | Service protocols, Models | Screen state (`isLoading`, `errorMessage`, data), user intents | Touch DTOs, endpoints, networking |
| **Service** (`final class`) | Repository protocols, Models | Business rules (validation, combining repos, upload-then-create) | Build requests, decode JSON |
| **Repository** (`final class`) | `APIClient`, Endpoints, DTOs, Mappers | One call per method, DTO ⇄ Model, pagination | Contain business rules, touch UI |
| **APIClient** (`nonisolated`, `Sendable`) | `URLSession`, `TokenStore` | Auth header, refresh, error mapping, coding | Know about domain models |

`APIAuthService` is the one service that uses `APIClient` directly, because it owns the token lifecycle (save to Keychain, restore at launch, revoke on sign-out). Tokens never leave the data/auth layer; `AuthSession` carries only the user.

### Concurrency
- Build setting: default actor isolation = `MainActor`. ViewModels, Services and Repositories are main-actor; `APIClient.send` is `@concurrent`, so network and JSON decoding run off the main actor.
- Models and DTOs are `nonisolated struct … : Sendable`. Protocols are `Sendable`; all repository/service methods are `async throws`.
- Long-lived state is an `AsyncStream` (e.g. `authStateChanges`), never callbacks. `TokenRefresher` is an `actor` so concurrent 401s share one refresh.

```swift
protocol AuthServiceProtocol: Sendable {
  var authStateChanges: AsyncStream<AuthSession?> { get }
  func signInWithEmail(email: String, password: String) async throws -> UserModel
  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel
  func signInWithApple(identityToken: String, displayName: String?, userType: UserType?) async throws -> UserModel
  func signInWithGoogle(idToken: String, userType: UserType?) async throws -> UserModel
  func signOut() async throws
  func deleteAccount() async throws
}
```

---

## 5. Data Layer Rules

### 5.1 Contract first
- `docs/API.md` is the source of truth. Change it first, then server and app.
- DTOs mirror the wire shape exactly (camelCase, no `CodingKeys` needed). Enum-like fields are decoded as `String` and mapped with a safe fallback, so a new server value never breaks a whole page.
- Endpoints live in `APIEndpoints.swift`, one namespace per API section (`PostEndpoints.like(id:)`). Paths are relative to `/v1`.

### 5.2 Errors
- Repositories throw only `DataError`: `notFound`, `unauthorized`, `forbidden`, `conflict`, `validation(reason:)`, `network`, `server`, `decoding`. `CancellationError` passes through.
- The server's `code` decides the case; the HTTP status is the fallback. `validation(reason:)` carries the server's message for display.
- Services may translate to a domain error with a better message (`AuthError.invalidCredentials` for a 401 on login).

### 5.3 Auth & tokens
- Access token (15 min) + rotating refresh token (30 d) in the Keychain (`KeychainTokenStore`, this-device-only, after-first-unlock).
- On `401` the client refreshes **once** (single-flight) and retries; only a rejected refresh (`401` from `/auth/refresh`) clears the Keychain and `APIClient.sessionExpired` signs the user out. Every other refresh failure (429, 503, network, decoding) keeps the session and is thrown to the caller.
- Launch restore (`APIAuthService`): only `.unauthorized` signs out. Otherwise the tokens stay, the last `/me` (cached by `FileSessionUserCache` in Application Support, cleared on sign-out / delete) is shown as an offline session, and the restore retries with backoff and whenever the scene becomes active (`RootScreen` → `AppViewModel.sceneDidBecomeActive`).

### 5.4 Lists & uploads
- Every list is paginated: `Page<T> { items, nextCursor }`; pass `nextCursor` back to get the next page. No "download everything and filter in Swift".
- Images use the two-step `/uploads` flow (`UploadRepositoryProtocol`): get a ticket, `PUT` raw bytes, use `publicURL`. Max 10 MB, max 4 images per post.
- Counters (likes) come back from the server (`PostLikeState`); never increment locally and write back.

### 5.5 Config & secrets
- `Config/*.xcconfig` → `Info.plist` (`$(API_BASE_URL)`) → `AppConfig`. In xcconfig, `//` starts a comment, so URLs are written `http:/$()/localhost:8080`.
- `Debug.xcconfig` / `Release.xcconfig` are committed and contain no secrets; local values go in git-ignored `Secrets.xcconfig` (see `.example`). Leave `API_BASE_URL` empty to run fully in memory.
- Plain HTTP is allowed **only** for `localhost` and **only** in Debug (ATS exception inside `#ifdef DALIL_ALLOW_LOCALHOST_HTTP` in `Info.plist`, preprocessed per configuration). Edit that block as text — Xcode's plist editor drops `#ifdef` lines.
- The app never ships server secrets (JWT signing key, storage keys, payment keys).

### 5.6 Store (API.md §7)
Commerce gets its own models (`Models/Commerce/`), DTOs, `StoreEndpoints`, repository protocols and `API`/`InMemory` implementations in new files, wired through `AppContainer` like everything else.

---

## 6. Naming & Style

- Screens: `<Name>Screen` · ViewModels: `<Name>ViewModel` · Protocols: `<Name>Protocol` · Implementations: `API<Name>Repository`, `InMemory<Name>Repository` · Wire types: `<Name>DTO`, `<Name>RequestDTO`.
- Classes are `final` unless designed for inheritance.
- `// MARK: -` sections: Properties, Dependencies, Init, Body / Actions, Helpers (matches current code).
- 2-space indentation. No force unwraps in production paths.
- Errors are shown via the ViewModel's `errorMessage`; no `print` for user-facing failures.

Small cleanups still open: typo `QuikAccessView` → `QuickAccessView`, leftover `CPGAA` file headers.
