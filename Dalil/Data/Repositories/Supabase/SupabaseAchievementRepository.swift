//
//  SupabaseAchievementRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §5 and `GET /me/achievements`: the public `achievements` catalog and the caller's
/// `user_achievements` (RLS: owner only).
final class SupabaseAchievementRepository: AchievementRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - AchievementRepositoryProtocol

  func getAll() async throws -> [Achievement] {
    try await withDataErrors {
      let rows: [AchievementRowDTO] = try await client.from("achievements").select(AchievementRowDTO.columns)
        .order("xp_reward").order("title").execute().value
      return rows.map { $0.toDomain() }
    }
  }

  func mine() async throws -> [Achievement] {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let rows: [UserAchievementRowDTO] = try await client.from("user_achievements").select(UserAchievementRowDTO.columns)
        .eq("user_id", value: userId)
        .order("earned_at", ascending: false).order("achievement_id", ascending: false).execute().value
      return rows.map { $0.achievements.toDomain() }
    }
  }
}
