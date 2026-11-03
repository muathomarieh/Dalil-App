//
//  APIAuthService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Auth against our server. Owns the token lifecycle, so it is the one service that talks to `APIClient`
/// directly: tokens go to the `TokenStore` (Keychain), only the user leaves this class.
///
/// Launch: with stored tokens it loads `/me`. Only a rejected session (`DataError.unauthorized`) signs the
/// user out. Any other failure (offline, server down, …) keeps the tokens, shows the last cached user
/// (offline session) or stays unresolved ("restoring") when there is none, and retries with backoff and
/// whenever the app becomes active (`resumeSession()`).
final class APIAuthService: AuthServiceProtocol {

  // MARK: - Dependencies
  private let client: APIClient
  private let tokenStore: any TokenStore
  private let userRepository: UserRepositoryProtocol
  private let userCache: any SessionUserCache
  private let retryDelay: @Sendable (_ attempt: Int) -> Duration

  // MARK: - Private Properties
  private let broadcaster = AuthStateBroadcaster()
  private var expiryTask: Task<Void, Never>?
  private var retryTask: Task<Void, Never>?
  /// `true` while stored tokens have not been confirmed by `/me` yet.
  private(set) var needsRestore = false
  private var isRestoring = false
  private var failedAttempts = 0
  /// Bumped by every sign-in / sign-out so a late restore result never overrides a newer session.
  private var generation = 0

  // MARK: - Init
  /// Starts restoring the stored session immediately; subscribers get the result via `authStateChanges`.
  /// - Parameter retryDelay: wait before restore attempt `n + 1` after `n` failures (default 2 s doubling, max 60 s).
  init(client: APIClient,
       tokenStore: any TokenStore,
       userRepository: UserRepositoryProtocol,
       userCache: any SessionUserCache = InMemorySessionUserCache(),
       retryDelay: @escaping @Sendable (_ attempt: Int) -> Duration = APIAuthService.defaultRetryDelay) {
    self.client = client
    self.tokenStore = tokenStore
    self.userRepository = userRepository
    self.userCache = userCache
    self.retryDelay = retryDelay

    expiryTask = Task { [weak self, sessionExpired = client.sessionExpired] in
      for await _ in sessionExpired {
        self?.endSession()
      }
    }
    Task { await restoreSession() }
  }

  nonisolated static func defaultRetryDelay(_ attempt: Int) -> Duration {
    .seconds(min(60, 2 << min(max(attempt - 1, 0), 5)))
  }

  // MARK: - State
  var authStateChanges: AsyncStream<AuthSession?> { broadcaster.stream() }
  var currentSession: AuthSession? { broadcaster.current }

  /// Loads `/me` with the Keychain tokens (refreshing them if needed).
  func restoreSession() async {
    guard tokenStore.load() != nil else {
      needsRestore = false
      userCache.clear()
      broadcaster.send(nil)
      return
    }
    guard !isRestoring else { return }
    isRestoring = true
    needsRestore = true
    let generation = generation
    defer { isRestoring = false }

    do {
      let user = try await userRepository.me()
      guard generation == self.generation else { return }
      needsRestore = false
      failedAttempts = 0
      userCache.save(user)
      broadcaster.send(AuthSession(user: user))
    } catch DataError.unauthorized {
      guard generation == self.generation else { return }
      endSession()
    } catch is CancellationError {
      return
    } catch {
      guard generation == self.generation else { return }
      /// Offline, server down, rate limited…: keep the tokens and show the last known account.
      if broadcaster.current == nil, let cached = userCache.load() {
        broadcaster.send(AuthSession(user: cached))
      }
      failedAttempts += 1
      scheduleRetry()
    }
  }

  /// Retries an unconfirmed session right away (the app became active). No-op once restored.
  func resumeSession() async {
    guard needsRestore else { return }
    retryTask?.cancel()
    retryTask = nil
    await restoreSession()
  }

  // MARK: - Email
  func signInWithEmail(email: String, password: String) async throws -> UserModel {
    do {
      return try await authenticate(AuthEndpoints.login(LoginRequestDTO(email: email, password: password)))
    } catch DataError.unauthorized {
      throw AuthError.invalidCredentials
    }
  }

  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel {
    guard password.count >= 8 else { throw AuthError.weakPassword }
    let body = RegisterRequestDTO(email: email, password: password, displayName: displayName, userType: userType.rawValue)
    do {
      return try await authenticate(AuthEndpoints.register(body))
    } catch DataError.conflict {
      throw AuthError.emailAlreadyInUse
    }
  }

  // MARK: - Apple / Google
  func signInWithApple(identityToken: String, displayName: String?, userType: UserType?) async throws -> UserModel {
    let body = AppleSignInRequestDTO(identityToken: identityToken, displayName: displayName, userType: userType?.rawValue)
    return try await authenticate(AuthEndpoints.apple(body))
  }

  func signInWithGoogle(idToken: String, userType: UserType?) async throws -> UserModel {
    try await authenticate(AuthEndpoints.google(GoogleSignInRequestDTO(idToken: idToken, userType: userType?.rawValue)))
  }

  // MARK: - Sign Out / Delete
  /// Revokes the refresh token on the server (best effort) and clears the local session.
  func signOut() async throws {
    if let refreshToken = tokenStore.load()?.refreshToken {
      _ = try? await client.send(AuthEndpoints.logout(refreshToken: refreshToken))
    }
    endSession()
  }

  func deleteAccount() async throws {
    try await userRepository.deleteMe()
    endSession()
  }

  // MARK: - Helpers
  private func authenticate(_ endpoint: Endpoint<AuthResponseDTO>) async throws -> UserModel {
    let response = try await client.send(endpoint)
    tokenStore.save(response.tokens(receivedAt: .now))
    let user = response.user.toDomain()
    generation += 1
    stopRestoring()
    userCache.save(user)
    broadcaster.send(AuthSession(user: user))
    return user
  }

  /// Signed out for good: tokens and cached user gone, subscribers get `nil`.
  private func endSession() {
    generation += 1
    stopRestoring()
    tokenStore.clear()
    userCache.clear()
    broadcaster.send(nil)
  }

  private func stopRestoring() {
    needsRestore = false
    failedAttempts = 0
    retryTask?.cancel()
    retryTask = nil
  }

  private func scheduleRetry() {
    retryTask?.cancel()
    let delay = retryDelay(failedAttempts)
    retryTask = Task { [weak self] in
      do {
        try await Task.sleep(for: delay)
      } catch {
        return
      }
      guard let self else { return }
      self.retryTask = nil
      await self.restoreSession()
    }
  }
}
