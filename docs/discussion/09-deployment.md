# 9. Deployment and project management

## Environments

| Environment | Backend | Used for |
|---|---|---|
| Offline / sample data | None. In-memory repositories over sample data, simulated App Store | Previews, unit tests, demos without internet |
| Local | Supabase running in Docker (`supabase start`) at `127.0.0.1:54321` | Developing and testing migrations and functions |
| Production | Hosted Supabase project "Dalil" (Frankfurt) | TestFlight and App Store builds |

The app picks the backend from build configuration: Xcode `.xcconfig` → `Info.plist` → `AppConfig`.
If the Supabase URL or key is missing, the app runs on sample data, so a fresh clone works with no setup.

## Configuration and secrets

- `Debug.xcconfig` and `Release.xcconfig` are committed and contain **no secrets**.
- Real values go in `Secrets.xcconfig` and `.env`, which **git ignores**.
- Server secrets (OpenAI key, payment and cron secrets) are set with `supabase secrets set` and
  never stored in the repository.
- Plain-HTTP exceptions for `localhost` exist only in Debug builds (a preprocessed `Info.plist`).

## Release pipeline

1. **Build:** `xcodebuild archive` in the Release configuration. The archive contains the iPhone/iPad
   app with the Apple Watch app and the widget extension embedded.
2. **Sign:** automatic signing with the team's certificates. Bundle IDs: `com.eightbitbiss.Dalil`,
   `.watchkitapp`, `.widgets`, and the App Group `group.com.eightbitbiss.Dalil`.
3. **Upload:** `xcodebuild -exportArchive` with an App Store Connect **API key**. No password or
   two-factor prompt is needed, so it can be automated.
4. **Process:** Apple checks the build (about 10 minutes for version 1.0, build 1).
5. **Test:** **TestFlight** internal group "Team", which gets every new build automatically.
6. **Export compliance:** `ITSAppUsesNonExemptEncryption = NO`, because the app only uses standard HTTPS.

Backend deployment: `supabase db push` applies new migrations, and `supabase functions deploy <name>`
deploys server functions.

## Version control

- **Git** with feature branches (for example `feature/supabase`), hosted on **GitHub**.
- 80 commits since 8 January 2026. The full history includes the earlier Vapor server.
- The database schema is versioned as 41 ordered migration files, so every database change is reviewed like code.
- Large or generated files (training images, virtual environments, model checkpoints, generated
  audio) are git-ignored. Only the scripts, licences list, report and final Core ML model are committed.

## Documentation in the repository

| Document | Content |
|---|---|
| `ARCHITECTURE.md` | Binding architecture and folder rules |
| `docs/API.md` | The API contract: shapes, rules, errors |
| `docs/database/` | Tables, policies, functions, queries, migrations, testing, manual setup steps |
| `docs/AI_PLAN.md` | AI chat, voice guide, Apple Watch, agent plan |
| `docs/STORE.md`, `docs/STORE_TECH.md` | The store, from the product and technical side |
| `supabase/functions/README.md` | Every server function, its secrets and deployment |
| `ml/landmark-recognition/README.md` + `report/` | ML pipeline, dataset and evaluation report |
| `content/SOURCES.md` | Sources for the place guide text |
| `docs/discussion/` | These pages |

## Cost control

| Item | Control |
|---|---|
| OpenAI (chat, voice, transcription) | Per-user daily limits on the server. About $0.0005 per chat answer. A monthly budget should be set on the OpenAI project |
| Embeddings | Only new or changed chunks are embedded (content hash). Building the whole knowledge base costs under $0.001 |
| ElevenLabs narration | Generated once and stored, so there is no cost per listen. 6 files cost about $0.63 |
| Supabase | Single project. Images resized before upload, file size limits on buckets |
| CI | Docs-only changes skip CI. macOS runner minutes are limited |

## Development methodology

- **Iterative and incremental:** features were built one at a time (core app → Supabase migration →
  store → AI chat → voice guide → Apple Watch → emergency, accessibility, widgets → narration),
  each one tested and committed before the next.
- **Contract-first backend:** the API contract and the migrations change first, then the app.
