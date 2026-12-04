//
//  PhotoChallengeMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

nonisolated extension PhotoChallengeResultDTO {
  func toDomain() throws -> PhotoChallengeReward {
    PhotoChallengeReward(
      alreadyCompleted: alreadyCompleted,
      xpAwarded: xpAwarded,
      completedAt: try PostgresTimestamp.require(completedAt),
      unlockedAchievements: achievements.map { $0.toDomain() }
    )
  }
}

nonisolated extension UnlockedAchievementDTO {
  func toDomain() -> Achievement {
    Achievement(
      id: id,
      title: title,
      description: description,
      imageURL: imageUrl,
      rarity: Achievement.AchievementRarity(rawValue: rarity) ?? .common,
      xpReward: xpReward
    )
  }
}
