# Dalil — App Architecture & Conventions

> Status: **DRAFT — for agreement.** Nothing in the code changes until this is approved.
> Once agreed, every new file and every refactor follows these rules.

---

## 1. Principles

1. **Layered, one direction:** `View → ViewModel → Service → Repository → Supabase`. A layer only talks to the one directly below it.
2. **Protocol-first OOP:** every Service and Repository has a protocol. Concrete classes are `final` and implement exactly one protocol.
3. **Dependency injection, not singletons:** dependencies come in through `init`. No `static let shared` in our code (third-party SDK singletons are wrapped and injected once).
4. **Backend-agnostic models:** files in `Models/` import only `Foundation` (and `SwiftUI` only when a model needs `Color`). No SDK types leak into Models, ViewModels or Views.
5. **The database enforces the rules:** integrity, permissions and counters live in Postgres (constraints, RLS, triggers, functions), not only in Swift.

---

## 2. Folder Structure

```
Dalil/                                  ← repo root
├── ARCHITECTURE.md
├── supabase/                           ← backend as code (Supabase CLI), NOT in the Xcode target
│   ├── config.toml
│   ├── migrations/                     ← versioned SQL, one change per file
│   │   ├── 20261101000000_init_profiles.sql
│   │   ├── 20261101000100_places.sql
│   │   └── ...
│   └── seed.sql                        ← local/dev data only
│
└── Dalil/                              ← app target
    ├── App/
    │   ├── DalilApp.swift              ← @main, builds AppContainer (composition root)
    │   ├── AppContainer.swift          ← creates & wires all dependencies, ViewModel factories
    │   ├── AppViewModel.swift          ← session + global app state
    │   └── Router.swift
    │
    ├── Config/
    │   ├── AppConfig.swift             ← reads SUPABASE_URL / SUPABASE_ANON_KEY from Info.plist
    │   ├── Debug.xcconfig              ← keys live here (git-ignored)
    │   └── Release.xcconfig
    │
    ├── Models/                         ← pure domain models (Place, Post, UserModel, Achievement…)
    │
    ├── Data/                           ← everything that knows about Supabase
    │   ├── Supabase/
    │   │   └── SupabaseClientFactory.swift   ← builds ONE SupabaseClient, injected (no singleton)
    │   ├── DTOs/                       ← row types that mirror tables (snake_case CodingKeys)
    │   │   ├── ProfileRow.swift
    │   │   ├── PlaceRow.swift
    │   │   └── PostRow.swift
    │   ├── Mappers/                    ← DTO ⇄ Model conversion
    │   ├── Repositories/
    │   │   ├── Protocols/              ← UserRepositoryProtocol, PlaceRepositoryProtocol…
    │   │   └── Supabase/               ← SupabaseUserRepository, SupabasePlaceRepository…
    │   └── DataError.swift             ← maps PostgrestError / AuthError → app errors
    │
    ├── Services/                       ← business logic, backend-agnostic
    │   ├── Protocols/                  ← AuthServiceProtocol, UserServiceProtocol…
    │   ├── AuthService.swift
    │   ├── UserService.swift
    │   ├── PlaceService.swift
    │   ├── PostService.swift
    │   ├── AchievementService.swift
    │   └── StorageService.swift
    │
    ├── Screens/                        ← one folder per screen
    │   ├── Home/
    │   │   ├── HomeExplorerScreen.swift
    │   │   ├── ViewModel/
    │   │   │   └── HomeViewModel.swift
    │   │   └── Views/                  ← views used ONLY by Home
    │   │       ├── CitiesExplorerHeader.swift
    │   │       └── CityCard.swift
    │   ├── Details/
    │   │   ├── DetailsScreen.swift
    │   │   ├── ViewModel/
    │   │   ├── SectionsView/
    │   │   └── Views/
    │   ├── Authentication/  Community/  Profile/  Settings/
    │   ├── AI/  AddPost/  Store/  Main/  Root/  Welcome/
    │   └── …
    │
    ├── Views/                          ← views shared by 2+ screens
    │   ├── General/                    ← small generic pieces (GlassCard, SearchBar, TopBarView…)
    │   ├── ButtonsStyles/
    │   ├── AppTextField/
    │   └── AITextField/
    │
    ├── Utils/                          ← extensions & helpers (Array, Color&Gradient, Text…)
    ├── Resources/                      ← Assets, Localizable, fonts
    │
    └── Preview/
        └── PreviewContainer.swift      ← AppContainer built with mock repositories, for #Preview

DalilTests/
    ├── Mocks/                          ← MockUserRepository, MockPlaceService…
    └── …Tests.swift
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

`DalilApp` creates **one** `AppContainer` and hands it down. Nothing else constructs services.

```swift
@main
struct DalilApp: App {
  @State private var container = AppContainer.live()

  var body: some Scene {
    WindowGroup {
      RootScreen(container: container)
        .environment(container)
    }
  }
}
```

```swift
@MainActor
final class AppContainer {
  // Services (exposed as protocols only)
  let authService: AuthServiceProtocol
  let userService: UserServiceProtocol
  let placeService: PlaceServiceProtocol
  let postService: PostServiceProtocol
  let achievementService: AchievementServiceProtocol
  let storageService: StorageServiceProtocol

  init(authService: AuthServiceProtocol, userService: UserServiceProtocol, /* … */) { /* assign */ }

  /// Production wiring
  static func live() -> AppContainer {
    let client = SupabaseClientFactory.make(config: .current)
    let userRepo = SupabaseUserRepository(client: client)
    let placeRepo = SupabasePlaceRepository(client: client)
    // …
    return AppContainer(
      authService: AuthService(auth: client.auth, userRepository: userRepo),
      userService: UserService(repository: userRepo),
      placeService: PlaceService(repository: placeRepo),
      // …
    )
  }

  // ViewModel factories
  func makeAppViewModel() -> AppViewModel { AppViewModel(authService: authService, userService: userService, …) }
  func makeHomeViewModel() -> HomeViewModel { HomeViewModel(placeService: placeService) }
  func makeDetailsViewModel(placeId: UUID) -> DetailsViewModel { … }
}
```

> `static func live()` is a **factory**, not a singleton — it returns a new instance and holds no global state.

### How screens get their ViewModel

```swift
struct HomeExplorerScreen: View {
  @State private var viewModel: HomeViewModel

  init(viewModel: HomeViewModel) {
    _viewModel = State(initialValue: viewModel)
  }
}

// parent / router:
HomeExplorerScreen(viewModel: container.makeHomeViewModel())
```

- Screen-scoped ViewModels: created by the parent via the container factory and passed in `init`.
- App-wide state (`AppViewModel`, `AppRouter`): placed once with `.environment(...)` at `RootScreen`, read with `@Environment(AppViewModel.self)`.
- **Banned:** `DependencyContainer.shared`, calling `Supabase`/`client` from a View or ViewModel, creating a Service inside a ViewModel.

### Previews & tests

```swift
#Preview {
  HomeExplorerScreen(viewModel: PreviewContainer.make().makeHomeViewModel())
}
```

`PreviewContainer` builds an `AppContainer` with in-memory mock repositories — previews never hit the network. Tests do the same with `DalilTests/Mocks`.

---

## 4. Layer Responsibilities

| Layer | Knows about | Does | Must NOT |
|---|---|---|---|
| **View** | ViewModel, shared Views | Layout, binding, user events → ViewModel | Call services, hold business logic |
| **ViewModel** (`@MainActor @Observable final class`) | Service protocols, Models | Screen state (`isLoading`, `errorMessage`, data), user intents | Import Supabase, build queries |
| **Service** (`final class`) | Repository protocols, Models | Business rules (XP/levels, validation, combining repos) | Import Supabase, build queries |
| **Repository** (`final class`) | `SupabaseClient`, DTOs, Mappers | Queries, RPC calls, mapping DTO ⇄ Model, error mapping | Contain business rules, touch UI |

Concurrency: protocols are `Sendable`, all repository/service methods are `async throws`. Long-lived listeners (auth state, realtime) are exposed as `AsyncStream`, not callbacks.

```swift
protocol AuthServiceProtocol: Sendable {
  var authStateChanges: AsyncStream<AuthSession?> { get }   // our own type, not Supabase's
  func signInWithEmail(email: String, password: String) async throws -> UserModel
  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel
  func signInWithGoogle(idToken: String, accessToken: String) async throws -> UserModel
  func signOut() async throws
}
```

---

## 5. Database (Supabase + Postgres) — Rules

### 5.1 Schema-as-code
- All schema changes are **SQL migrations** in `supabase/migrations/`, created with `supabase migration new <name>`, reviewed, committed. **Never** edit the production schema by hand in the dashboard.
- Develop against the local stack (`supabase start`), then push migrations to the remote project.
- `seed.sql` holds sample places/achievements for local dev only.

### 5.2 Table design
- Primary keys: `uuid primary key default gen_random_uuid()`. User-owned profile row uses `id uuid references auth.users(id) on delete cascade`.
- Naming: `snake_case`, plural tables (`places`, `posts`), FK columns `<entity>_id`.
- Every table has `created_at timestamptz not null default now()` and `updated_at timestamptz not null default now()` maintained by a shared `set_updated_at()` trigger — the app never sets timestamps.
- `not null` by default; `check` constraints for ranges (`rating between 0 and 5`, `level >= 1`).
- Fixed sets → Postgres `enum` types (`user_type`, `place_category`, `achievement_rarity`).
- **Normalize — no ID arrays.** Many-to-many is a join table with a composite PK:
  - `user_achievements(user_id, achievement_id, earned_at)` replaces `UserModel.achievementsIDs`
  - `post_likes(user_id, post_id, created_at)` replaces `UserModel.likedPostIDs`
  - `place_images(place_id, path, position)` replaces `Place.images`
- Nested value objects that are always read with their parent (e.g. `opening_hours`, `settings`) may be `jsonb` **with a check on shape**; anything we filter or join on gets real columns.
- Never duplicate a whole row: `Post` stores `author_id`, and the author profile is fetched with an embedded select (`select("*, author:profiles(*)")`) instead of copying `UserModel` into the post.

### 5.3 Indexes & performance
- Index every foreign key and every column used in `where` / `order by` (e.g. `posts(author_id, created_at desc)`, `places(category, rating desc)`).
- Search uses Postgres full-text: a generated `tsvector` column + `GIN` index on `places`, queried via `textSearch`. **No "download everything and filter in Swift."**
- Every list query is **paginated** (keyset on `created_at, id`, or `.range()` for small lists).
- Select only needed columns for list screens.

### 5.4 Correctness & atomicity
- **No read-modify-write from the client.** Counters and multi-step changes run in Postgres:
  - `likes_count` maintained by a trigger on `post_likes` insert/delete (or computed with a view).
  - XP / level-up / awarding achievements → `security definer` SQL functions called via `.rpc("award_xp", …)`, executed in one transaction.
- Profile row is created by an `after insert on auth.users` trigger, so signup can never leave a user without a profile.
- Unique constraints back business rules (one like per user per post = composite PK).

### 5.5 Security
- **RLS enabled on every table**, with explicit policies per operation (`select`, `insert`, `update`, `delete`). Example: anyone authenticated can read posts; only `auth.uid() = author_id` can update/delete.
- Use `(select auth.uid())` in policies (evaluated once per query — Supabase performance recommendation).
- The app ships **only the anon/publishable key**. The `service_role` key never enters the app or the repo.
- Keys live in git-ignored `.xcconfig` files → `Info.plist` → `AppConfig`.
- Storage: buckets `avatars` and `post-images`, files under `<user_id>/…`, with storage policies so users can only write to their own folder.
- Run Supabase **security & performance advisors** after each migration.

### 5.6 Swift side
- DTOs mirror table rows exactly (`CodingKeys` in snake_case, or a decoder with `.convertFromSnakeCase`).
- Mappers convert DTO → domain Model; Views never see DTOs.
- Repositories translate `PostgrestError` / `AuthError` into our `DataError` (`notFound`, `unauthorized`, `conflict`, `network`, `unknown`).

---

## 6. Firebase Removal Plan

After this document is approved, in this order:

1. **Remove SDKs:** drop the `firebase-ios-sdk` package (FirebaseAuth, FirebaseCore, FirebaseDatabase, FirebaseFirestore, FirebaseStorage) from the project; update `Package.resolved`.
2. **Delete files:** `GoogleService-Info.plist`, `AppDelegate.swift` (only used for `FirebaseApp.configure()`), the whole `Services/Firebase/` folder.
3. **Clean models:** remove `import FirebaseFirestore` / `FirebaseAuth` and `@DocumentID` from `Achievement`, `Place`, `Post`, `UserModel`; IDs become `UUID`.
4. **Clean ViewModels:** remove `FirebaseAuth` imports from `AppViewModel`, `AuthViewModel`; auth state comes from `AuthServiceProtocol.authStateChanges`.
5. **Add Supabase:** `supabase-swift` package, `AppConfig`, `SupabaseClientFactory`, DTOs, repositories, services in the new folders.
6. **Replace `DependencyContainer.shared`** (RootScreen, HomeExplorerScreen, AuthenticationScreen, and all `#Preview`s) with `AppContainer` injection + `PreviewContainer`.
7. **Google Sign-In:** keep the `GoogleSignIn-iOS` package (native sheet), then pass the ID token to `supabase.auth.signInWithIdToken(credentials: .init(provider: .google, idToken:, accessToken:))`. The client ID moves from `GoogleService-Info.plist` to the xcconfig; the URL scheme in `Info.plist` stays.
8. **Migrations:** write the initial schema (profiles, places, place_images, posts, post_likes, achievements, user_achievements, RLS, triggers, functions).

---

## 7. Naming & Style

- Screens: `<Name>Screen` · ViewModels: `<Name>ViewModel` · Protocols: `<Name>Protocol` · Supabase impls: `Supabase<Name>Repository`.
- Classes are `final` unless designed for inheritance.
- `// MARK: -` sections: Properties, Dependencies, Init, Body / Actions, Helpers (matches current code).
- 2-space indentation (matches current code).
- Errors are shown via the ViewModel's `errorMessage`; no `print` for user-facing failures.

Small cleanups we'll do along the way: rename `struct CPGAAApp` → `DalilApp`, fix typo `QuikAccessView` → `QuickAccessView`, update leftover `CPGAA` file headers.

---

## 8. Open Questions

1. Supabase project: use an existing project or create a new one? (Region close to users — e.g. `eu-central-1` / `me-central-1`.)
2. Do we need **realtime** (live community feed / likes), or is pull-to-refresh enough for now?
3. Should `Place` data be editable by `Business` users (needs ownership column + RLS), or admin-only?
4. Keep Google Sign-In, and add **Sign in with Apple** (required by App Store if any third-party login exists)?
