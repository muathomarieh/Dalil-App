# 10. Likely discussion questions

Short answers. Each one links to the page with the details.

## Security and data

**Are passwords hashed? With what?**
Yes. Supabase Auth stores only a **bcrypt** hash, which is salted and deliberately slow. Neither the
app nor Dalil's code ever stores or sees a password. Passwords need at least 8 characters, and email
must be confirmed before the first sign-in. → [Security](04-security-and-privacy.md)

**Why bcrypt and not SHA-256 for passwords?**
SHA-256 is fast, so an attacker can test billions of guesses per second. bcrypt is slow on purpose
and adds a unique salt to each password, which defeats rainbow tables and makes two identical
passwords produce different hashes.

**Where else is hashing used?**
- SHA-256 of the sign-in nonce for Apple and Google (stops a stolen ID token being replayed).
- A hashed one-time token for Apple Watch sign-in.
- HMAC-SHA256 signatures on payment webhooks, and SHA-256 certificate pinning for Apple's root certificate.
- SHA-256 content hashes for change detection in the AI knowledge base, and perceptual hashes to
  remove duplicate training images.

**Is data encrypted?**
In transit, always: HTTPS/TLS, and plain HTTP is allowed only for `localhost` in debug builds. At
rest, Supabase encrypts its disks (AES-256). Session tokens are in the iOS Keychain. Posts and
profiles are not encrypted per user, because the server must search and display them. RLS protects them.

**How do you stop one user reading or changing another user's data?**
Row-Level Security policies on all 28 tables (77 policies), column-level grants and server-side
functions. The database checks the user id inside the signed JWT (`auth.uid()`). The app is not trusted.

**What stops a user from giving themselves XP or changing their role?**
Those columns aren't writable by users (column grants). XP and levels are computed by database
triggers. `admin` can be set only by hand on the server.

**Where are the API keys? Can someone extract them from the app?**
The app contains only Supabase's **publishable** key, which is designed to be public. Every paid or
privileged key (OpenAI, service role, payment secrets) lives only on the server.

**How do you prevent SQL injection?**
The app never builds SQL strings. It uses the PostgREST API and parameterised SQL functions, and
functions set a fixed `search_path`.

**What happens when a user deletes their account?**
The `delete-account` function deletes all their uploaded files in every bucket, then the auth user.
Database rows are removed by `ON DELETE CASCADE`.

## Architecture and code

**What architecture did you use and why?**
MVVM with a service layer and a repository layer, with calls going one direction (View → ViewModel →
Service → Repository → Supabase). It separates concerns, makes each layer testable, and let us
replace the whole backend (Vapor → Supabase) without rewriting the UI. → [Architecture](02-architecture.md)

**Which design patterns are in the code?**
Repository, dependency injection with a composition root, factory, protocol-oriented programming,
DTO and mapper, strategy/adapter (payment providers, App Store client), observer (`@Observable`,
`AsyncStream`), router, and in-memory test doubles.

**Why no singletons?**
Singletons hide dependencies and make tests share state. Everything is passed in through `init`
from one `AppContainer`.

**How is concurrency handled?**
Swift structured concurrency (`async`/`await`, task groups, `AsyncStream`). The UI runs on the
main actor, and models are `Sendable`.

**Why SwiftUI and native rather than Flutter or React Native?**
The app depends heavily on Apple-only frameworks: ARKit/RealityKit, Core ML, on-device speech,
WidgetKit, watchOS, StoreKit and Sign in with Apple. Native access is simpler and faster, and it
gives the best accessibility support.

## Database and backend

**Why PostgreSQL / Supabase and not Firebase?**
The data is relational (orders, items, sellers, likes) and needs transactions and constraints.
Authorization can be written as SQL policies next to the data. It is open-source PostgreSQL, so
there is no lock-in, and pgvector covers AI search in the same database. → [Database](05-database.md)

**How do you avoid two people buying the last item?**
Checkout is one database transaction that locks the cart and product rows (`SELECT … FOR UPDATE`) and
checks the stock. It also takes an idempotency key, so a retried request doesn't create a second order.
A concurrency test script runs many parallel checkouts to check this.

**How is pagination done?**
Keyset (cursor) pagination, not `OFFSET`. It stays fast and doesn't duplicate or skip rows when new
posts arrive.

**How is the schema versioned?**
41 ordered SQL migration files in Git. The database can be rebuilt from them at any time.

## AI and ML

**How does the AI guide avoid making things up?**
Retrieval-Augmented Generation: Dalil's own guide text is embedded into vectors (pgvector). The
closest passages are found for each question and given to the model, which is told to prefer them
and not to invent prices or hours. → [AI and ML](06-ai-and-ml.md)

**What is an embedding? Which similarity measure?**
A list of 1536 numbers that represents the meaning of a text (`text-embedding-3-small`). Similar
meanings give nearby vectors. We use **cosine similarity** with an HNSW index.

**How much does the AI cost, and how do you stop abuse?**
About $0.0005 per answer. Limits are enforced on the server per user per day: 30 questions,
8,000 spoken characters and 600 seconds of transcription. Replies are capped at 600 tokens.

**Tell us about your own ML model.**
A 4-class image classifier (Petra, Qusayr Amra, Qasr Kharana, other) built with **transfer
learning** on MobileNetV3-Large. It was trained on 2,171 openly licensed images with hard negatives,
augmentation, class weighting and label smoothing. On a held-out test set: **93.9% accuracy, macro F1
0.941, ROC-AUC 0.991**. It was calibrated with temperature scaling (ECE 0.105 → 0.029) and runs on the
device with Core ML.

**How did you avoid data leakage between train and test?**
Near-duplicates were found with perceptual hashing, and photos by the same author within the same
hour were grouped. Each group stays in one split. The test set was used only once, for the final report.

**Why does the model sometimes say "not sure"?**
When the calibrated confidence is below 0.72 it says so instead of guessing. That threshold was
chosen on validation for at least 95% precision on place claims (96.3% on test).

**Why run the classifier and the wake word on the device?**
Privacy (photos, and everything said before a question is asked, don't leave the phone), no network cost, and
it works offline. Spoken questions do go to the server: the on-device recognizer misheard quiet speech and
Jordanian names, and the answer needs the network anyway.

## Platform, accessibility and testing

**How is the app accessible?**
Dynamic Type with layouts that adapt to large text, plus in-app text size, bold text and reduce
motion settings. Also VoiceOver labels, adaptive iPad layouts, and full Arabic right-to-left support.
→ [Platform features](07-platform-features.md)

**How is it localized?**
732 strings in Xcode String Catalogs, all translated to Arabic. Layouts mirror automatically for
right-to-left, and a test fails if any Arabic translation is missing.

**How did you test it?**
239 unit tests (Swift Testing), contract tests between the app and the database, UI tests (XCUITest),
SQL tests for security policies and business rules, Deno tests for server functions, a concurrency
test for checkout, and CI on GitHub Actions. → [Testing](08-testing-and-quality.md)

**How do widgets get data without the network?**
The app writes a JSON snapshot and thumbnails into a shared App Group container. Widgets only read it
and open the app through deep links.

**How does the Apple Watch sign in?**
Through the paired iPhone: the server issues a one-time hashed token, the phone passes it over
WatchConnectivity, and the watch exchanges it for its own session.

**How is the app distributed for testing?**
Release archive → upload with an App Store Connect API key → Apple processing → TestFlight internal
group. → [Deployment](09-deployment.md)

## Limitations and future work

- Production checkout for physical goods waits for a local payment provider (Tap, HyperPay or PayTabs).
  The design already supports adding one.
- In-depth content covers 3 sites. Adding more is content work, not code work.
- Phase B: an AI **agent** that can take actions (plan a day, add to the bag, draft a post), each
  change confirmed by the user.
- More real 3D models to replace the placeholder monument.
- Optional end-to-end encryption is not planned for public social content, because it would stop search.
