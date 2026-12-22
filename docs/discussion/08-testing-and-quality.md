# 8. Testing and quality

## Test pyramid

| Level | Tool | Size | What it covers |
|---|---|---|---|
| Unit tests (app) | **Swift Testing** (`@Test`, `#expect`) | 25 files, 239 tests | ViewModels, services, mappers, error mapping, AI streaming parser, gamification, store, emergency, widgets, watch, localization |
| Repository tests | Swift Testing + `StubURLProtocol` | in the above | Real `Supabase*` repositories against fake HTTP responses, no network |
| Contract tests | Swift Testing | `ContractTests` | Every database column the app selects exists in the migrations. The 6 App Store products match in all four places they are listed |
| Integration tests | Swift Testing, live local Supabase | `LiveSupabaseIntegrationTests` (off by default) | The app's repositories against a real local backend |
| UI tests | **XCUITest** | 7 files | Launch, a screenshot tour, the launch splash and post comments, settings → emergency, narration playback, widgets added to the Home Screen and their links |
| Database tests | SQL test scripts | 10 files | Row-level security, post comments, gamification, storage policies, store rules, AI limits, bug reports |
| Concurrency test | Shell script | `checkout_concurrency_check.sh` | Many parallel checkouts must never oversell stock |
| Server function tests | **Deno test** | `ai_chat_test.ts` | Emotion-tag stripping, SSE parsing, OpenAI stream parsing, language detection, context building |
| ML evaluation | Python (scikit-learn) | `evaluate.py` | Held-out test metrics, calibration, threshold (see [AI and ML](06-ai-and-ml.md)) |

## How testability was designed in

- **Every repository has an in-memory twin**, so services and ViewModels are tested without a network or database.
- **Dependency injection** lets a test pass in fakes (`AuthFakes`, `GamificationFakes`, `LandmarkFakes`, `NarrationFakes`).
- **`StubURLProtocol`** intercepts `URLSession`, so the real networking code runs against
  recorded responses (including streamed AI answers).
- **Fixtures** (`Fixtures.swift`, `CommerceFixtures.swift`, `ContractFixtures.swift`) give realistic sample data.
- **Debug launch shortcuts** (`DALIL_DEMO_ROUTE`, `DALIL_DEMO_USER`…) open the app directly on any
  screen, which UI tests and screenshots use.

## Continuous Integration

GitHub Actions workflow `.github/workflows/ios.yml`:
- Runs on every pull request and every push to `main`, on a **macOS 26** runner with Xcode 26.
- Builds the app and runs the unit tests (`DalilTests`) on the newest iPhone simulator.
- Skips changes to documentation, the website or the backend only. Repeat runs on the same
  branch cancel each other. The job has read-only permissions.
- UI tests run locally rather than on CI, because they are slow and unreliable on shared runners.

## Code quality conventions

- One-direction layering and folder rules, written down in `ARCHITECTURE.md` and followed by every file.
- One main type per file, named after the type. `final` classes. No force unwraps in production paths.
- `@Observable` (Swift's modern observation), never the older `ObservableObject`.
- Swift concurrency safety: `Sendable` models and DTOs, main-actor UI by default, `async`/`await` instead of callbacks.
- One error type upward (`DataError`), user-facing messages from ViewModels.
- The database contract lives in `docs/API.md`. Contract tests catch drift between the app and the database.
- SwiftUI **previews** for screens, using in-memory data.

## Manual verification

- Features are run on the simulator and checked with screenshots in English and Arabic, at normal
  and accessibility text sizes, on iPhone and iPad.
- The live backend is checked with SQL (for example: all 3 places have both narration links).
- Build 1.0 (1) runs on real devices through TestFlight.
