//
//  AchievementMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension AchievementRowDTO {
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
