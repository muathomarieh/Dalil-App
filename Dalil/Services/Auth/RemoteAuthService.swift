//
//  RemoteAuthService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Auth against the backend (`AuthRepositoryProtocol`, Supabase Auth in the app). Tokens stay inside
/// the repository (supabase-swift keeps them in the Keychain and refreshes them); only the user leaves.
///
/// Launch: with a stored session it loads the profile. Only a rejected session (`DataError.unauthorized`)
/// signs the user out. Any other failure (offline, backend down, …) keeps the session, shows the last
/// cached user (offline session) or stays unresolved ("restoring") when there is none, and retries with
/// backoff and whenever the app becomes active (`resumeSession()`).
final class RemoteAuthService: AuthServiceProtocol {

  // MARK: - Dependencies
  private let auth: AuthRepositoryProtocol
  private let userRepository: UserRepositoryProtocol
  private let userCache: any SessionUserCache
  private let retryDelay: @Sendable (_ attempt: Int) -> Duration

  // MARK: - Private Properties
  private let broadcaster = AuthStateBroadcaster()
  private var endedTask: Task<Void, Never>?
  private var retryTask: Task<Void, Never>?
  /// `true` while the stored session has not been confirmed by loading the profile yet.
  private(set) var needsRestore = false
  private var isRestoring = false
  private var failedAttempts = 0
  /// Bumped by every sign-in / sign-out so a late restore result never overrides a newer session.
  private var generation = 0

  // MARK: - Init
  /// Starts restoring the stored session immediately; subscribers get the result via `authStateChanges`.
  /// - Parameter retryDelay: wait before restore attempt `n + 1` after `n` failures (default 2 s doubling, max 60 s).
  init(auth: AuthRepositoryProtocol,
       userRepository: UserRepositoryProtocol,
       userCache: any SessionUserCache = InMemorySessionUserCache(),
       retryDelay: @escaping @Sendable (_ attempt: Int) -> Duration = RemoteAuthService.defaultRetryDelay) {
    self.auth = auth
    self.userRepository = userRepository
    self.userCache = userCache
    self.retryDelay = retryDelay

    endedTask = Task { [weak self, ended = auth.sessionEnded()] in
      for await _ in ended {
        self?.backendEndedSession()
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

  /// Loads the profile with the stored session (the repository refreshes it if needed).
  func restoreSession() async {
    guard auth.hasStoredSession else {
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
      await auth.signOut()
      endSession()
    } catch is CancellationError {
      return
    } catch {
      guard generation == self.generation else { return }
      /// Offline, backend down, rate limited…: keep the session and show the last known account.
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
      try await auth.signIn(email: email, password: password)
    } catch DataError.unauthorized {
      throw AuthError.invalidCredentials
    }
    return try await completeSignIn()
  }

  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel {
    guard password.count >= 8 else { throw AuthError.weakPassword }
    let isSignedIn: Bool
    do {
      isSignedIn = try await auth.signUp(email: email, password: password, displayName: displayName, userType: userType)
    } catch DataError.conflict {
      throw AuthError.emailAlreadyInUse
    }
    guard isSignedIn else { throw AuthError.emailConfirmationRequired }
    return try await completeSignIn()
  }

  // MARK: - Apple / Google
  func signInWithApple(identityToken: String, nonce: String?, displayName: String?, userType: UserType?) async throws -> UserModel {
    try await auth.signIn(with: .apple, idToken: identityToken, accessToken: nil, nonce: nonce)
    return try await completeFederatedSignIn(displayName: displayName, userType: userType)
  }

  func signInWithGoogle(_ credential: GoogleCredential, nonce: String?, userType: UserType?) async throws -> UserModel {
    try await auth.signIn(with: .google, idToken: credential.idToken, accessToken: credential.accessToken, nonce: nonce)
    return try await completeFederatedSignIn(displayName: nil, userType: userType)
  }

  // MARK: - Sign Out / Delete
  /// Revokes this device's session (best effort) and clears the local state.
  func signOut() async throws {
    generation += 1
    await auth.signOut()
    endSession()
  }

  func deleteAccount() async throws {
    try await userRepository.deleteMe()
    generation += 1
    await auth.signOut()
    endSession()
  }

  // MARK: - Password Reset

  func sendPasswordReset(email: String) async throws {
    try await auth.sendPasswordReset(email: email, redirectTo: DeepLink.resetPassword.url)
  }

  func openPasswordResetLink(_ url: URL) async throws -> UserModel {
    try await auth.signIn(fromPasswordResetLink: url)
    return try await completeSignIn()
  }

  func updatePassword(_ password: String) async throws {
    guard password.count >= 8 else { throw AuthError.weakPassword }
    try await auth.updatePassword(password)
  }

  // MARK: - Helpers

  /// The backend accepted the credentials: load the profile and publish the session. If the profile
  /// can't be loaded the half-open session is dropped, so the user can simply retry.
  private func completeSignIn() async throws -> UserModel {
    do {
      let user = try await userRepository.me()
      generation += 1
      stopRestoring()
      userCache.save(user)
      broadcaster.send(AuthSession(user: user))
      return user
    } catch {
      await auth.signOut()
      throw error
    }
  }

  /// `signInWithIdToken` can't carry metadata, so a first Apple / Google sign-in that picked Business
  /// records it with `set_user_type` (ignored for existing accounts). Apple sends the name only once.
  private func completeFederatedSignIn(displayName: String?, userType: UserType?) async throws -> UserModel {
    if userType == .Business {
      do {
        try await auth.chooseUserType(.Business)
      } catch {
        await auth.signOut()
        throw error
      }
    }
    if let displayName {
      _ = try? await userRepository.updateMe(UserProfileUpdate(displayName: displayName))
    }
    return try await completeSignIn()
  }

  /// The backend dropped the session (refresh token revoked, account deleted elsewhere).
  private func backendEndedSession() {
    guard broadcaster.current != nil || needsRestore else { return }
    endSession()
  }

  /// Signed out for good: cached user gone, subscribers get `nil`.
  private func endSession() {
    generation += 1
    stopRestoring()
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
