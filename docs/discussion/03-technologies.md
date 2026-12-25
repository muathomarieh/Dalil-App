# 3. Technologies, tools and libraries

## Programming languages

| Language | Used for |
|---|---|
| **Swift** (Swift 6 compiler in Xcode 26, Swift 5 language mode with approachable concurrency) | iPhone, iPad, Apple Watch and widget apps, unit and UI tests |
| **SQL (PostgreSQL 17, PL/pgSQL)** | Database schema, row-level security, triggers, business logic, SQL tests |
| **TypeScript** (on **Deno**) | Server functions (Supabase Edge Functions) and their tests |
| **Python** | Training the landmark-recognition model, building the AI knowledge base |
| **HTML / CSS** | The public website |

## Apple frameworks (first-party, no extra install)

| Framework | What Dalil uses it for |
|---|---|
| SwiftUI | All user interfaces (iPhone, iPad, Watch, widgets) |
| Observation (`@Observable`) | ViewModel state that updates the UI automatically |
| Swift Concurrency, Synchronization | `async`/`await`, tasks, `AsyncStream`, thread-safe state |
| Foundation, URLSession | Networking, JSON, streaming responses (Server-Sent Events) |
| AuthenticationServices | Sign in with Apple |
| CryptoKit | SHA-256 for the sign-in nonce |
| Security / Keychain (through supabase-swift) | Storing session tokens securely |
| StoreKit 2 | In-app purchases of digital items |
| ARKit + RealityKit | Augmented reality: placing 3D monument models (USDZ) in the room |
| Core ML + Vision | Running the landmark classifier on the device |
| Speech (`SpeechAnalyzer`) | On-device wake word and live captions for the voice guide, and its fallback recognizer |
| AVFoundation | Recording audio, playing narration and the AI voice |
| MapKit | Maps, reverse geocoding, nearby hospitals |
| CoreLocation | The user's location on the Emergency screen |
| WidgetKit + AppIntents | Home Screen, Lock Screen and Control Center widgets |
| WatchConnectivity, WatchKit | Communication between iPhone and Apple Watch, the watch app |
| PhotosUI, ImageIO | Picking photos, resizing images |
| UIKit (small parts) | Scene-level traits (bold text), things SwiftUI doesn't cover |

## Third-party libraries (Swift Package Manager)

| Package | Version | Why |
|---|---|---|
| **supabase-swift** | 2.55.7 | Official Supabase client: auth, database (PostgREST), storage, functions, Keychain session |
| **GoogleSignIn-iOS** | 9.1.0 | Google Sign-In |
| **RiveRuntime** (rive-ios) | 6.30.0 | The animated oryx mascot (a Rive state machine: idle, listening, thinking, talking, happy, sad, wave) |

These bring in their own dependencies (resolved automatically): AppAuth, GTMAppAuth,
GTMSessionFetcher, GoogleUtilities, AppCheck, Promises, swift-crypto, swift-asn1,
swift-http-types, swift-clocks, swift-concurrency-extras, xctest-dynamic-overlay and
swift-issue-reporting.

**Why so few libraries:** fewer dependencies mean a smaller attack surface, fewer breaking updates
and a smaller app. Apple's own frameworks cover networking, JSON, crypto, AR, ML and speech.

## Backend: Supabase

| Supabase part | What it is | Used for |
|---|---|---|
| PostgreSQL 17 | Relational database | All app data |
| PostgREST | Automatic REST API over the database | Reading and writing tables, calling SQL functions |
| GoTrue (Supabase Auth) | Authentication server | Email, Apple, Google sign-in, JWTs, password hashing |
| Storage | S3-compatible file storage | Avatars, post and product photos, place images, 3D models, narration audio |
| Edge Functions | TypeScript on Deno, run close to users | AI, checkout, purchase verification, account deletion, watch sign-in |
| pg_cron | Scheduled jobs inside PostgreSQL | Expiring unpaid orders |
| pgvector | Vector similarity search | Finding the right guide passages for the AI (RAG) |
| pg_trgm | Trigram text search | Fuzzy place search |
| pgcrypto | Crypto functions in SQL | The seed script uses `crypt()` to bcrypt-hash the demo users' passwords. UUIDs come from PostgreSQL's built-in `gen_random_uuid()` |

Why Supabase instead of a custom server: it is standard PostgreSQL (no lock-in to a proprietary
database), security is written as SQL policies next to the data, and it removes server
maintenance. The project started on a custom Vapor (Swift) server and moved to Supabase. The old
server is still in the Git history.

## AI and ML services and tools

| Tool | Used for |
|---|---|
| OpenAI Responses API (`gpt-6-luna`) | The AI guide's answers, streamed |
| OpenAI `text-embedding-3-small` (1536 dimensions) | Turning guide text and questions into vectors for search |
| OpenAI Realtime (`gpt-realtime-2.1-mini`, voice "marin") | The oryx's spoken voice |
| OpenAI `gpt-transcribe` | Speech-to-text for spoken questions (iPhone and Apple Watch) |
| ElevenLabs text-to-speech | Pre-recorded narration of each place's description (Arabic and English) |
| PyTorch 2.15, torchvision 0.29 | Training the landmark classifier (MobileNetV3-Large) |
| coremltools 9.0 | Converting the trained model to Core ML |
| scikit-learn, NumPy, SciPy, Matplotlib | Metrics, calibration, plots for the model report |
| ImageHash, Pillow | Duplicate removal and image processing for the dataset |

## Design and content tools

| Tool | Used for |
|---|---|
| Rive | The interactive oryx animation (`dalil.riv`) |
| Xcode asset catalogs, SF Symbols | Icons, colours (light and dark), images |
| String Catalogs (`.xcstrings`) | Arabic and English text |
| Wikimedia Commons (open licences) | Training images for the landmark model, each licence recorded in `manifest.csv` |

## Developer tools

| Tool | Used for |
|---|---|
| Xcode 26 | Building, debugging, Instruments, simulators |
| Swift Testing, XCTest / XCUITest | Unit tests, UI tests |
| Supabase CLI + Docker | Running the full backend locally, migrations, deploying functions |
| Deno | Running and testing server functions |
| Git + GitHub | Version control. GitHub Actions for CI |
| App Store Connect + TestFlight | Distributing test builds to devices |
| `xcodebuild`, `simctl` | Command-line builds, tests and simulator automation |
