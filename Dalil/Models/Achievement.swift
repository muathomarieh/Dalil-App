struct Achievement: Identifiable, Codable {
  @DocumentID var id: String?
  let title: String
  let description: String
  let imageURL: String
  let rarity: AchievementRarity
  let xpReward: Int
  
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