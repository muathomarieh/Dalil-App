//
//  AuthSession.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

/// Backend-agnostic signed-in session, emitted by `AuthServiceProtocol.authStateChanges`.
/// Tokens never leave the data layer; the session only carries the user.
nonisolated struct AuthSession: Hashable, Sendable {
  let user: UserModel

  var userId: String { user.id }
}

/// Who issued a federated ID token (Sign in with Apple / Google).
nonisolated enum IdentityProvider: String, Hashable, Sendable {
  case apple
  case google
}

/// What Google Sign-In hands back for the backend (`AuthServiceProtocol.signInWithGoogle`).
nonisolated struct GoogleCredential: Hashable, Sendable {
  let idToken: String
  /// Lets the backend check the ID token's `at_hash` claim.
  let accessToken: String?
}
