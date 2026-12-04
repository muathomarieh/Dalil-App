//
//  PhotoChallengeDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// Body of `rpc/complete_photo_challenge`.
nonisolated struct PhotoChallengeParamsDTO: Encodable, Sendable {
  let pPlaceId: String

  enum CodingKeys: String, CodingKey {
    case pPlaceId = "p_place_id"
  }
}

/// JSON returned by `rpc/complete_photo_challenge` (camelCase keys, built in SQL).
nonisolated struct PhotoChallengeResultDTO: Codable, Sendable {
  let alreadyCompleted: Bool
  let xpAwarded: Int
  let completedAt: String
  let achievements: [UnlockedAchievementDTO]
}

/// An achievement the completion unlocked; `xpReward` is the XP actually credited.
nonisolated struct UnlockedAchievementDTO: Codable, Sendable {
  let id: String
  let slug: String
  let title: String
  let description: String
  let imageUrl: String
  let rarity: String
  let xpReward: Int
}
