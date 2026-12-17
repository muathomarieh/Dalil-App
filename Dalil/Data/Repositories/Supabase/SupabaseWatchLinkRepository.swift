//
//  SupabaseWatchLinkRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import Supabase

/// `POST /functions/v1/watch-session`: a one-time magic-link token for the signed-in user, which the
/// Apple Watch verifies to get its own session (supabase/functions/watch-session).
final class SupabaseWatchLinkRepository: WatchLinkRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - WatchLinkRepositoryProtocol
  func makeWatchSignInToken() async throws -> WatchSignInToken {
    try await withDataErrors {
      let response: WatchSessionResponseDTO = try await client.functions.invoke(
        "watch-session",
        options: FunctionInvokeOptions(method: .post)
      )
      return WatchSignInToken(tokenHash: response.tokenHash, userId: response.userId.lowercased())
    }
  }
}
