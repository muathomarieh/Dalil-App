//
//  AchievementDTO.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated struct AchievementDTO: Codable, Sendable {
  let id: String
  let title: String
  let description: String
  let imageURL: String
  let rarity: String
  let xpReward: Int
}
