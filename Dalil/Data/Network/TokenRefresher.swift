//
//  TokenRefresher.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Serializes token refreshes: however many requests hit `401` at once, only one `/auth/refresh` is sent
/// and every caller gets its result. Only a rejected refresh token (`401` from `/auth/refresh`) clears the
/// session and reports it; every other failure (rate limit, 503, network, decoding, …) keeps the tokens and
/// is surfaced to the caller, so a flaky moment never signs the user out.
actor TokenRefresher {

  // MARK: - Dependencies
  private let tokenStore: any TokenStore
  private let onSessionExpired: @Sendable () -> Void

  // MARK: - Private Properties
  private var inFlight: Task<AuthTokens, any Error>?

  // MARK: - Init
  init(tokenStore: any TokenStore, onSessionExpired: @escaping @Sendable () -> Void) {
    self.tokenStore = tokenStore
    self.onSessionExpired = onSessionExpired
  }

  // MARK: - Refresh

  /// Returns tokens newer than `staleAccessToken`, refreshing only if nobody else already did.
  /// - Parameter perform: exchanges a refresh token for a new pair (the network call).
  func refresh(after staleAccessToken: String,
               using perform: @escaping @Sendable (_ refreshToken: String) async throws -> AuthTokens) async throws -> AuthTokens {
    if let inFlight {
      return try await inFlight.value
    }

    guard let current = tokenStore.load() else {
      throw DataError.unauthorized
    }
    if current.accessToken != staleAccessToken {
      return current
    }

    let tokenStore = tokenStore
    let onSessionExpired = onSessionExpired
    let task = Task<AuthTokens, any Error> {
      do {
        let tokens = try await perform(current.refreshToken)
        tokenStore.save(tokens)
        return tokens
      } catch {
        let mapped = APIError.map(error)
        if let dataError = mapped as? DataError, dataError == .unauthorized {
          tokenStore.clear()
          onSessionExpired()
        }
        throw mapped
      }
    }

    inFlight = task
    defer { inFlight = nil }
    return try await task.value
  }
}
