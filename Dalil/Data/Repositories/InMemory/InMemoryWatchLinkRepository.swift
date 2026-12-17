//
//  InMemoryWatchLinkRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// Offline stand-in for `watch-session`. A watch app built without a backend runs on sample data
/// and is always "signed in", so it never uses this token.
final class InMemoryWatchLinkRepository: WatchLinkRepositoryProtocol {

  // MARK: - Private Properties
  private let userId: String

  // MARK: - Init
  init(userId: String = SampleData.traveler.id) {
    self.userId = userId
  }

  // MARK: - WatchLinkRepositoryProtocol
  func makeWatchSignInToken() async throws -> WatchSignInToken {
    WatchSignInToken(tokenHash: "in-memory", userId: userId)
  }
}
