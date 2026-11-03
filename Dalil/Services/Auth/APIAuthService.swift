//
//  APIAuthService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Auth against our server. Owns the token lifecycle, so it is the one service that talks to `APIClient`
/// directly: tokens go to the `TokenStore` (Keychain), only the user leaves this class.
final class APIAuthService: AuthServiceProtocol {

  // MARK: - Dependencies
  private let client: APIClient
  private let tokenStore: any TokenStore
  private let userRepository: UserRepositoryProtocol

  // MARK: - Private Properties
  private let broadcaster = AuthStateBroadcaster()
  private var expiryTask: Task<Void, Never>?

  // MARK: - Init
  /// Starts restoring the stored session immediately; subscribers get the result via `authStateChanges`.
  init(client: APIClient, tokenStore: any TokenStore, userRepository: UserRepositoryProtocol) {
    self.client = client
    self.tokenStore = tokenStore
    self.userRepository = userRepository

    expiryTask = Task { [weak self, sessionExpired = client.sessionExpired] in
      for await _ in sessionExpired {
        self?.broadcaster.send(nil)
      }
    }
    Task { await restoreSession() }
  }

  // MARK: - State
  var authStateChanges: AsyncStream<AuthSession?> { broadcaster.stream() }
  var currentSession: AuthSession? { broadcaster.current }

  /// Loads `/me` with the Keychain tokens (refreshing them if needed).
  func restoreSession() async {
    guard tokenStore.load() != nil else {
      broadcaster.send(nil)
      return
    }
    do {
      broadcaster.send(AuthSession(user: try await userRepository.me()))
    } catch DataError.unauthorized {
      tokenStore.clear()
      broadcaster.send(nil)
    } catch {
      /// Offline or server down: keep the tokens so the next launch can try again.
      broadcaster.send(nil)
    }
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
    tokenStore.clear()
    broadcaster.send(nil)
  }

  func deleteAccount() async throws {
    try await userRepository.deleteMe()
    tokenStore.clear()
    broadcaster.send(nil)
  }

  // MARK: - Helpers
  private func authenticate(_ endpoint: Endpoint<AuthResponseDTO>) async throws -> UserModel {
    let response = try await client.send(endpoint)
    tokenStore.save(response.tokens(receivedAt: .now))
    let user = response.user.toDomain()
    broadcaster.send(AuthSession(user: user))
    return user
  }
}
