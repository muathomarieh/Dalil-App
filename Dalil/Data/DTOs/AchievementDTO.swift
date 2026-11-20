//
//  AchievementDTO.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Row of `public.achievements` (publicly readable catalog).
nonisolated struct AchievementRowDTO: Codable, Sendable {
  static let columns = "id,title,description,image_url,rarity,xp_reward"

  let id: String
  let title: String
  let description: String
  let imageUrl: String
  let rarity: String
  let xpReward: Int

  enum CodingKeys: String, CodingKey {
    case id, title, description, rarity
    case imageUrl = "image_url"
    case xpReward = "xp_reward"
  }
}

/// Row of `public.user_achievements` with its achievement embedded (owner-only by RLS).
nonisolated struct UserAchievementRowDTO: Codable, Sendable {
  static let columns = "earned_at,achievement_id,achievements(\(AchievementRowDTO.columns))"

  let earnedAt: String
  let achievementId: String
  let achievements: AchievementRowDTO

  enum CodingKeys: String, CodingKey {
    case achievements
    case earnedAt = "earned_at"
    case achievementId = "achievement_id"
  }
}
