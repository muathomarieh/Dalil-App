//
//  SupabaseAuthRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// Supabase Auth (GoTrue) through supabase-swift, which persists the session in the Keychain and
/// refreshes it before it expires. The only type that signs in or out of the `SupabaseClient`.
final class SupabaseAuthRepository: AuthRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - Session

  var hasStoredSession: Bool { client.auth.currentSession != nil }

  func sessionEnded() -> AsyncStream<Void> {
    let changes = client.auth.authStateChanges
    return AsyncStream { continuation in
      let task = Task {
        for await change in changes where change.event == .signedOut || change.event == .userDeleted {
          continuation.yield()
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // MARK: - Email

  func signIn(email: String, password: String) async throws {
    try await withDataErrors {
      _ = try await client.auth.signIn(email: email, password: password)
    }
  }

  /// `displayName` / `userType` travel as user metadata; the `handle_new_user` trigger creates the
  /// profile from them. With email confirmations on, the response has no session yet.
  func signUp(email: String, password: String, displayName: String, userType: UserType) async throws -> Bool {
    try await withDataErrors {
      let response = try await client.auth.signUp(
        email: email,
        password: password,
        data: ["displayName": .string(displayName), "userType": .string(userType.rawValue)]
      )
      return response.session != nil
    }
  }

  // MARK: - Apple / Google

  func signIn(with provider: IdentityProvider, idToken: String, accessToken: String?, nonce: String?) async throws {
    let credentials = OpenIDConnectCredentials(
      provider: provider == .apple ? .apple : .google,
      idToken: idToken,
      accessToken: accessToken,
      nonce: nonce
    )
    try await withDataErrors {
      _ = try await client.auth.signInWithIdToken(credentials: credentials)
    }
  }

  func chooseUserType(_ userType: UserType) async throws {
    try await withDataErrors {
      try await client.rpc("set_user_type", params: SetUserTypeParamsDTO(pUserType: userType.rawValue)).execute()
    }
  }

  // MARK: - Sign Out

  /// `.local`: revokes only this device's refresh token, like the old `/auth/logout`.
  func signOut() async {
    try? await client.auth.signOut(scope: .local)
  }

  // MARK: - Password Reset

  /// PKCE: the code verifier stays on this device, so the link must be opened on the phone that asked.
  func sendPasswordReset(email: String, redirectTo: URL) async throws {
    try await withDataErrors {
      try await client.auth.resetPasswordForEmail(email, redirectTo: redirectTo)
    }
  }

  func signIn(fromPasswordResetLink url: URL) async throws {
    try await withDataErrors {
      _ = try await client.auth.session(from: url)
    }
  }

  func updatePassword(_ password: String) async throws {
    try await withDataErrors {
      _ = try await client.auth.update(user: UserAttributes(password: password))
    }
  }
}
