//
//  Achievement.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import SwiftUI

struct Achievement: Identifiable, Codable {
  var id: String?
  let title: String
  let description: String
  let imageURL: String
  let rarity: AchievementRarity
  let xpReward: Int
  
  var viewID: String {
    id ?? UUID().uuidString
  }
  
  enum AchievementRarity: String, Codable {
    case common
    case rare
    case epic
    case legendary
  }
}

struct LevelTitle: Codable {
  let level: Int
  let title: String
  let requiredXP: Int
}
