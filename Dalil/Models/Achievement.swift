//
//  Achievement.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

nonisolated struct Achievement: Identifiable, Hashable, Sendable {
  let id: String
  let title: String
  let description: String
  let imageURL: String
  let rarity: AchievementRarity
  let xpReward: Int

  enum AchievementRarity: String, CaseIterable, Hashable, Sendable {
    case common
    case rare
    case epic
    case legendary
  }
}

nonisolated struct LevelTitle: Hashable, Sendable {
  let level: Int
  let title: String
  let requiredXP: Int
}
