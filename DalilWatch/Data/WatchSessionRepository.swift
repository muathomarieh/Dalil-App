//
//  WatchSessionRepository.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import Supabase

/// The watch's own Supabase session. It never signs in with a password: the iPhone sends a one-time
/// token (`WatchLinkMessage.signIn`) and the watch verifies it here.
protocol WatchSessionRepositoryProtocol: Sendable {
  /// The signed-in user's id (lowercased), restoring and refreshing the stored session; `nil` when signed out.
  func currentUserId() async -> String?
  /// Verifies the phone's token; returns the user id.
  func signIn(with token: WatchSignInToken) async throws -> String
  /// Forgets the session on this watch only.
  func signOut() async
}

/// supabase-swift keeps the session in the watch's Keychain and refreshes it on its own.
final class SupabaseWatchSessionRepository: WatchSessionRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - WatchSessionRepositoryProtocol
  func currentUserId() async -> String? {
    try? await client.currentUserId()
  }

  func signIn(with token: WatchSignInToken) async throws -> String {
    try await withDataErrors {
      let response = try await client.auth.verifyOTP(tokenHash: token.tokenHash, type: .magiclink)
      guard case .session(let session) = response else { throw DataError.unauthorized }
      return session.user.id.uuidString.lowercased()
    }
  }

  func signOut() async {
    try? await client.auth.signOut(scope: .local)
  }
}

/// No backend: the sample traveler is always signed in.
final class InMemoryWatchSessionRepository: WatchSessionRepositoryProtocol {

  // MARK: - WatchSessionRepositoryProtocol
  func currentUserId() async -> String? { SampleData.traveler.id }

  func signIn(with token: WatchSignInToken) async throws -> String { token.userId }

  func signOut() async {}
}
