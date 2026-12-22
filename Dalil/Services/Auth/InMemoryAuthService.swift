//
//  InMemoryAuthService.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

/// Local auth over `InMemoryStore`, for previews, tests and the offline fallback.
final class InMemoryAuthService: AuthServiceProtocol {

  // MARK: - Dependencies
  private let store: InMemoryStore

  // MARK: - Private Properties
  /// lowercased email → (user id, password)
  private var credentials: [String: (userId: String, password: String)] = [:]
  /// Apple / Google subject (the token itself here) → user id
  private var federatedUsers: [String: String] = [:]
  private let broadcaster = AuthStateBroadcaster()

  // MARK: - Init
  /// - Parameter credentials: email → password for users already in `store`.
  init(store: InMemoryStore, credentials: [String: String] = [:]) {
    self.store = store
    for (email, password) in credentials {
      if let user = store.users.values.first(where: { $0.email.lowercased() == email.lowercased() }) {
        self.credentials[email.lowercased()] = (user.id, password)
      }
    }
    broadcaster.send(store.currentUser.map(AuthSession.init))
  }

  // MARK: - State
  var authStateChanges: AsyncStream<AuthSession?> { broadcaster.stream() }
  var currentSession: AuthSession? { broadcaster.current }

  // MARK: - Email
  func signInWithEmail(email: String, password: String) async throws -> UserModel {
    guard let entry = credentials[email.lowercased()], entry.password == password,
          let user = store.users[entry.userId] else {
      throw AuthError.invalidCredentials
    }
    return signIn(user)
  }

  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel {
    guard password.count >= 8 else { throw AuthError.weakPassword }
    guard credentials[email.lowercased()] == nil else { throw AuthError.emailAlreadyInUse }

    let user = makeUser(email: email, displayName: displayName, userType: userType)
    store.users[user.id] = user
    credentials[email.lowercased()] = (user.id, password)
    return signIn(user)
  }

  // MARK: - Apple / Google
  func signInWithApple(identityToken: String, nonce: String?, displayName: String?, userType: UserType?) async throws -> UserModel {
    federatedSignIn(subject: "apple:\(identityToken)", displayName: displayName ?? "Apple User", userType: userType)
  }

  func signInWithGoogle(_ credential: GoogleCredential, nonce: String?, userType: UserType?) async throws -> UserModel {
    federatedSignIn(subject: "google:\(credential.idToken)", displayName: "Google User", userType: userType)
  }

  // MARK: - Sign Out / Delete
  func signOut() async throws {
    store.currentUserId = nil
    broadcaster.send(nil)
  }

  func deleteAccount() async throws {
    let user = try store.requireCurrentUser()
    try await InMemoryUserRepository(store: store).deleteMe()
    credentials = credentials.filter { $0.value.userId != user.id }
    federatedUsers = federatedUsers.filter { $0.value != user.id }
    broadcaster.send(nil)
  }

  // MARK: - Password Reset

  /// No email in memory: the request is accepted like the server does for any address.
  func sendPasswordReset(email: String) async throws {}

  /// The in-memory "link" signs in the user whose email is in the `email` query item.
  func openPasswordResetLink(_ url: URL) async throws -> UserModel {
    let email = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "email" }?.value
    guard let email, let entry = credentials[email.lowercased()], let user = store.users[entry.userId] else {
      throw DataError.validation(reason: String(localized: "This password reset link is invalid or has expired."))
    }
    return signIn(user)
  }

  func updatePassword(_ password: String) async throws {
    guard password.count >= 8 else { throw AuthError.weakPassword }
    let user = try store.requireCurrentUser()
    guard let key = credentials.first(where: { $0.value.userId == user.id })?.key else { return }
    credentials[key] = (user.id, password)
  }

  // MARK: - Helpers
  private func signIn(_ user: UserModel) -> UserModel {
    store.currentUserId = user.id
    broadcaster.send(AuthSession(user: user))
    return user
  }

  private func federatedSignIn(subject: String, displayName: String, userType: UserType?) -> UserModel {
    if let userId = federatedUsers[subject], let user = store.users[userId] {
      return signIn(user)
    }
    let user = makeUser(email: "\(UUID().uuidString.prefix(8))@privaterelay.dalil", displayName: displayName, userType: userType ?? .Traveler)
    store.users[user.id] = user
    federatedUsers[subject] = user.id
    return signIn(user)
  }

  private func makeUser(email: String, displayName: String, userType: UserType) -> UserModel {
    UserModel(
      id: UUID().uuidString.lowercased(),
      email: email,
      userType: userType,
      displayName: displayName,
      bio: "",
      avatarURL: nil,
      stats: .newUser,
      settings: .defaults,
      createdAt: Date(),
      updatedAt: Date()
    )
  }
}
