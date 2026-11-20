//
//  SupabaseClientFactory.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// Builds the one `SupabaseClient` of the app. Called only from the composition root (`AppContainer`).
///
/// The session (access + refresh token) is persisted by supabase-swift in the Keychain and refreshed
/// automatically; every PostgREST / Storage / Functions request carries the user's JWT, or the
/// publishable key when signed out.
nonisolated enum SupabaseClientFactory {

  /// - Parameters:
  ///   - authStorage: where the session lives. `nil` → the SDK's Keychain storage (the app); tests pass an in-memory one.
  ///   - session: tests pass a `StubURLProtocol` session.
  static func make(
    _ config: SupabaseConfig,
    authStorage: (any AuthLocalStorage)? = nil,
    session: URLSession = .shared,
    autoRefreshToken: Bool = true
  ) -> SupabaseClient {
    let auth: SupabaseClientOptions.AuthOptions = if let authStorage {
      .init(storage: authStorage, autoRefreshToken: autoRefreshToken, emitLocalSessionAsInitialSession: true)
    } else {
      .init(autoRefreshToken: autoRefreshToken, emitLocalSessionAsInitialSession: true)
    }
    return SupabaseClient(
      supabaseURL: config.url,
      supabaseKey: config.publishableKey,
      options: SupabaseClientOptions(
        // Row DTOs keep timestamps as text (keyset cursors need the exact value); RPC / function
        // JSON uses the API's ISO-8601 dates.
        db: .init(decoder: JSONCoding.makeDecoder()),
        auth: auth,
        global: .init(session: session),
        functions: .init(decoder: JSONCoding.makeDecoder())
      )
    )
  }
}

extension SupabaseClient {

  /// The signed-in user's id, lowercased like every id in the app. Refreshes an expired session;
  /// throws `Auth.AuthError.sessionMissing` (→ `DataError.unauthorized`) when signed out.
  func currentUserId() async throws -> String {
    try await auth.session.user.id.uuidString.lowercased()
  }
}
