//
//  ServiceTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Supabase
import Synchronization
import Testing
@testable import Dalil

@MainActor
struct PostServiceTests {

  private let store = SampleData.makeStore(signedIn: true)

  private var service: PostService {
    PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository())
  }

  @Test func rejectsEmptyPost() async {
    await #expect(throws: DataError.validation(reason: "Add some text or a photo.")) {
      try await service.createPost(PostDraft(text: "   ", hashtags: [], category: .personal), images: [])
    }
  }

  @Test func rejectsTooLongTextAndTooManyImages() async {
    let image = ImageUpload(data: Data([1]), contentType: .png)

    await #expect(throws: DataError.self) {
      try await service.createPost(PostDraft(text: String(repeating: "a", count: 501), hashtags: [], category: .food), images: [])
    }
    await #expect(throws: DataError.self) {
      try await service.createPost(PostDraft(text: "Hi", hashtags: [], category: .food), images: Array(repeating: image, count: 5))
    }
  }

  @Test func createsPostWithUploadedImagesAndCurrentAuthor() async throws {
    let image = ImageUpload(data: Data([1, 2, 3]), contentType: .jpeg)

    let post = try await service.createPost(
      PostDraft(text: " Sunset at Wadi Rum ", hashtags: ["wadirum"], category: .adventure, placeId: "petra"),
      images: [image, image]
    )

    #expect(post.text == "Sunset at Wadi Rum")
    #expect(post.author.id == SampleData.traveler.id)
    #expect(post.placeName == "Petra")
    #expect(post.imageURLs.count == 2)
    #expect(post.imageURLs.allSatisfy { $0.hasPrefix("file://") })

    let feed = try await service.getPosts(.feed, cursor: nil)
    #expect(feed.items.first?.id == post.id)
  }

  @Test func likeIsIdempotentAndCounted() async throws {
    let post = try await service.createPost(PostDraft(text: "Hello", hashtags: [], category: .personal), images: [])

    _ = try await service.setLiked(true, postId: post.id)
    let liked = try await service.setLiked(true, postId: post.id)
    #expect(liked == PostLikeState(likesCount: 1, likedByMe: true))

    let fetched = try await service.getPost(id: post.id)
    #expect(fetched.likesCount == 1)
    #expect(fetched.likedByMe)

    let unliked = try await service.setLiked(false, postId: post.id)
    #expect(unliked == PostLikeState(likesCount: 0, likedByMe: false))
  }

  @Test func onlyAuthorCanEditOrDelete() async throws {
    let other = UserModel(
      id: "other", email: "o@dalil.app", userType: .Traveler, displayName: "Other", bio: "", avatarURL: nil,
      stats: .newUser, settings: .defaults, createdAt: Date(), updatedAt: Date()
    )
    store.users[other.id] = other
    store.currentUserId = other.id

    await #expect(throws: DataError.forbidden) {
      try await service.deletePost(id: "post-treasury")
    }
    await #expect(throws: DataError.forbidden) {
      try await service.updatePost(id: "post-treasury", PostUpdate(text: "mine now"))
    }
  }

  @Test func paginatesWithCursor() async throws {
    for index in 0..<25 {
      _ = try await service.createPost(PostDraft(text: "Post \(index)", hashtags: [], category: .personal), images: [])
    }

    let first = try await service.getPosts(.feed, cursor: nil)
    let second = try await service.getPosts(.feed, cursor: first.nextCursor)

    #expect(first.items.count == 20)
    #expect(first.hasMore)
    #expect(second.items.count == 7)
    #expect(!second.hasMore)
    #expect(Set(first.items.map(\.id)).isDisjoint(with: second.items.map(\.id)))
  }
}

@MainActor
struct AuthAndUserServiceTests {

  @Test func inMemorySignUpEmitsSessionAndProfileUpdates() async throws {
    let store = SampleData.makeStore(signedIn: false)
    let auth = InMemoryAuthService(store: store)
    let users = UserService(repository: InMemoryUserRepository(store: store), uploads: InMemoryUploadRepository())

    var states = auth.authStateChanges.makeAsyncIterator()
    #expect(await states.next() == .some(nil))

    let user = try await auth.signUpWithEmail(email: "new@dalil.app", password: "password1", displayName: "New", userType: .Business)
    #expect(await states.next() == .some(AuthSession(user: user)))

    let updated = try await users.updateProfile(displayName: "Renamed", bio: "Bio")
    #expect(updated.displayName == "Renamed")
    #expect(try await users.getCurrentUser().bio == "Bio")

    await #expect(throws: AuthError.emailAlreadyInUse) {
      try await auth.signUpWithEmail(email: "NEW@dalil.app", password: "password1", displayName: "Dup", userType: .Traveler)
    }
  }

  @Test func inMemoryDeleteAccountRemovesData() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let auth = InMemoryAuthService(store: store)

    try await auth.deleteAccount()

    #expect(auth.currentSession == nil)
    #expect(store.users[SampleData.traveler.id] == nil)
    #expect(store.posts.isEmpty)
  }
}

// MARK: - Remote auth (Supabase in the app)

@MainActor
struct RemoteAuthServiceTests {

  private func makeAuth(
    _ backend: FakeAuthRepository,
    users: StubUserRepository? = nil,
    cache: InMemorySessionUserCache = InMemorySessionUserCache(),
    retryDelay: @escaping @Sendable (Int) -> Duration = { _ in .milliseconds(20) }
  ) -> RemoteAuthService {
    RemoteAuthService(auth: backend, userRepository: users ?? StubUserRepository(), userCache: cache, retryDelay: retryDelay)
  }

  private func waitUntil(_ condition: @escaping () -> Bool) async {
    for _ in 0..<500 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func emailSignInPublishesTheProfileAndSignOutClearsIt() async throws {
    let backend = FakeAuthRepository()
    let cache = InMemorySessionUserCache()
    let auth = makeAuth(backend, cache: cache)

    let user = try await auth.signInWithEmail(email: "sara@dalil.app", password: "password1")
    #expect(user.id == SampleData.traveler.id)
    #expect(auth.currentSession?.userId == user.id)
    #expect(cache.load()?.id == user.id)

    try await auth.signOut()
    #expect(auth.currentSession == nil)
    #expect(cache.load() == nil)
    #expect(backend.signOuts == 1)
  }

  @Test func rejectedCredentialsAreInvalidCredentials() async {
    let backend = FakeAuthRepository()
    backend.signInError = DataError.unauthorized
    let auth = makeAuth(backend)

    await #expect(throws: AuthError.invalidCredentials) {
      try await auth.signInWithEmail(email: "x@dalil.app", password: "wrongpass")
    }
  }

  @Test func signUpWithoutSessionAsksForEmailConfirmation() async {
    let backend = FakeAuthRepository()
    backend.signUpStartsSession = false
    let auth = makeAuth(backend)

    await #expect(throws: AuthError.emailConfirmationRequired) {
      try await auth.signUpWithEmail(email: "new@dalil.app", password: "password1", displayName: "New", userType: .Traveler)
    }
    #expect(auth.currentSession == nil)
  }

  @Test func firstBusinessSocialSignInRecordsTheTypeAndAppleName() async throws {
    let backend = FakeAuthRepository()
    let users = StubUserRepository()
    let auth = makeAuth(backend, users: users)

    _ = try await auth.signInWithApple(identityToken: "apple-jwt", nonce: "raw-nonce", displayName: "Sara Q", userType: .Business)
    #expect(backend.federated == [FakeAuthRepository.Federated(provider: .apple, idToken: "apple-jwt", accessToken: nil, nonce: "raw-nonce")])
    #expect(backend.chosenTypes == [.Business])
    #expect(users.updates.first?.displayName == "Sara Q")

    _ = try await auth.signInWithGoogle(GoogleCredential(idToken: "g-jwt", accessToken: "g-at"), nonce: "n2", userType: .Traveler)
    #expect(backend.chosenTypes == [.Business], "Traveler is the default; nothing to record")
    #expect(backend.federated.last?.accessToken == "g-at")
  }

  @Test func failedTypeChoiceDropsTheHalfOpenSession() async {
    let backend = FakeAuthRepository()
    backend.chooseTypeError = DataError.network
    let auth = makeAuth(backend)

    await #expect(throws: DataError.network) {
      try await auth.signInWithGoogle(GoogleCredential(idToken: "g", accessToken: nil), nonce: nil, userType: .Business)
    }
    #expect(auth.currentSession == nil)
    #expect(backend.signOuts == 1, "retrying signs in again and re-sends set_user_type")
  }

  @Test func restoresTheStoredSession() async {
    let backend = FakeAuthRepository(hasStoredSession: true)
    let auth = makeAuth(backend)

    var states = auth.authStateChanges.makeAsyncIterator()
    let restored = await states.next()
    #expect(restored??.user.id == SampleData.traveler.id)
  }

  @Test(.timeLimit(.minutes(1))) func offlineLaunchShowsTheCachedUserAndKeepsTheSession() async {
    let backend = FakeAuthRepository(hasStoredSession: true)
    let users = StubUserRepository(meResult: { throw DataError.network })
    let cache = InMemorySessionUserCache(user: SampleData.traveler)
    let auth = makeAuth(backend, users: users, cache: cache, retryDelay: { _ in .seconds(3600) })

    var states = auth.authStateChanges.makeAsyncIterator()
    let first = await states.next()
    #expect(first??.user.id == SampleData.traveler.id, "offline session from the cache, never nil")
    #expect(backend.signOuts == 0)
    #expect(cache.load() != nil)
    #expect(auth.needsRestore)
  }

  @Test(.timeLimit(.minutes(1))) func failedRestoreRetriesWithBackoffWithoutSigningOut() async {
    let online = Mutex(false)
    let attempts = Counter()
    let backend = FakeAuthRepository(hasStoredSession: true)
    let users = StubUserRepository(meResult: {
      attempts.increment()
      guard online.withLock({ $0 }) else { throw attempts.count == 1 ? DataError.network : DataError.server }
      return SampleData.traveler
    })
    let cache = InMemorySessionUserCache()
    let auth = makeAuth(backend, users: users, cache: cache)
    let states = Mutex<[String?]>([])
    let watcher = Task { for await session in auth.authStateChanges { states.withLock { $0.append(session?.user.id) } } }
    defer { watcher.cancel() }

    await waitUntil { attempts.count >= 2 }
    #expect(auth.currentSession == nil, "still restoring")
    #expect(states.withLock { $0 }.isEmpty, "nil is never broadcast")

    online.withLock { $0 = true }
    await waitUntil { auth.currentSession != nil }
    // The watcher receives the broadcast on its own task, possibly a moment after the session is set.
    await waitUntil { !states.withLock { $0 }.isEmpty }
    #expect(cache.load()?.id == SampleData.traveler.id, "the confirmed profile is cached for the next offline launch")
    #expect(states.withLock { $0 } == [SampleData.traveler.id])
    #expect(!auth.needsRestore)
    #expect(backend.signOuts == 0)
  }

  @Test(.timeLimit(.minutes(1))) func becomingActiveRetriesImmediately() async {
    let online = Mutex(false)
    let attempts = Counter()
    let backend = FakeAuthRepository(hasStoredSession: true)
    let users = StubUserRepository(meResult: {
      attempts.increment()
      guard online.withLock({ $0 }) else { throw DataError.network }
      return SampleData.traveler
    })
    let auth = makeAuth(backend, users: users, retryDelay: { _ in .seconds(3600) })
    await waitUntil { attempts.count >= 1 && auth.needsRestore }

    online.withLock { $0 = true }
    await auth.resumeSession()
    #expect(auth.currentSession?.user.id == SampleData.traveler.id)

    await auth.resumeSession() // restored: no further request
    #expect(attempts.count == 2)
  }

  @Test(.timeLimit(.minutes(1))) func rejectedSessionSignsOutAndClearsTheCache() async {
    let backend = FakeAuthRepository(hasStoredSession: true)
    let users = StubUserRepository(meResult: { throw DataError.unauthorized })
    let cache = InMemorySessionUserCache(user: SampleData.traveler)
    let auth = makeAuth(backend, users: users, cache: cache)

    var states = auth.authStateChanges.makeAsyncIterator()
    #expect(await states.next() == .some(nil))
    #expect(cache.load() == nil)
    #expect(backend.signOuts == 1)
  }

  @Test(.timeLimit(.minutes(1))) func sessionEndedByTheBackendSignsOut() async throws {
    let backend = FakeAuthRepository()
    let auth = makeAuth(backend)
    _ = try await auth.signInWithEmail(email: "sara@dalil.app", password: "password1")

    backend.endSessionFromBackend()
    await waitUntil { auth.currentSession == nil }
    #expect(auth.currentSession == nil)
  }

  @Test func deleteAccountCallsTheBackendThenSignsOut() async throws {
    let backend = FakeAuthRepository()
    let users = StubUserRepository()
    let auth = makeAuth(backend, users: users)
    _ = try await auth.signInWithEmail(email: "sara@dalil.app", password: "password1")

    try await auth.deleteAccount()
    #expect(users.deletions == 1)
    #expect(auth.currentSession == nil)
    #expect(backend.signOuts == 1)
  }

  @Test func fileCacheRoundTripsAndClears() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "dalil-cache-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = FileSessionUserCache(directory: directory)
    #expect(cache.load() == nil)
    cache.save(SampleData.traveler)
    #expect(FileSessionUserCache(directory: directory).load() == SampleData.traveler)
    cache.clear()
    #expect(cache.load() == nil)
  }

  @Test func nonceHashIsHexSHA256OfTheRawValue() {
    // echo -n abc | shasum -a 256
    #expect(AuthNonce(raw: "abc").hashed == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    let nonce = AuthNonce.make()
    #expect(nonce.raw.count >= 43)
    #expect(nonce.raw != AuthNonce.make().raw)
  }
}

// MARK: - Config

struct AppConfigTests {

  @Test func readsValuesFromInfoDictionary() {
    let config = AppConfig(infoDictionary: [
      "SUPABASE_URL": "http://127.0.0.1:54321", "SUPABASE_PUBLISHABLE_KEY": "anon-key",
      "GOOGLE_CLIENT_ID": "abc.apps.googleusercontent.com"
    ])

    #expect(config.supabase == SupabaseConfig(url: URL(string: "http://127.0.0.1:54321")!, publishableKey: "anon-key"))
    #expect(config.googleClientID == "abc.apps.googleusercontent.com")
  }

  @Test(arguments: ["", "  ", "$(SUPABASE_URL)", "localhost"])
  func treatsMissingURLAsUnset(value: String) {
    #expect(AppConfig(infoDictionary: ["SUPABASE_URL": value, "SUPABASE_PUBLISHABLE_KEY": "anon-key"]).supabase == nil)
  }

  @Test func urlWithoutKeyRunsInMemory() {
    #expect(AppConfig(infoDictionary: ["SUPABASE_URL": "http://127.0.0.1:54321", "SUPABASE_PUBLISHABLE_KEY": ""]).supabase == nil)
  }

  @Test @MainActor func liveFallsBackToInMemoryWithoutSupabase() {
    #expect(AppContainer.live(config: .offline).isUsingAPI == false)
    let config = AppConfig(supabase: SupabaseConfig(url: URL(string: "https://example.supabase.co")!, publishableKey: "anon"))
    #expect(AppContainer.supabase(
      client: SupabaseClientFactory.make(config.supabase!, authStorage: InMemoryAuthStorage(), autoRefreshToken: false),
      projectURL: config.supabase!.url, appStore: PreviewAppStoreClient()
    ).isUsingAPI)
  }
}
