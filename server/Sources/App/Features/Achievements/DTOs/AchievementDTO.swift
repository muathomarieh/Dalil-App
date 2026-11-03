import Vapor

/// API.md §5 `Achievement`.
struct AchievementDTO: Content {
    let id: String
    let title: String
    let description: String
    let imageURL: String
    let rarity: AchievementRarity
    let xpReward: Int

    init(_ achievement: Achievement) throws {
        self.id = try achievement.requireID().wire
        self.title = achievement.title
        self.description = achievement.achievementDescription
        self.imageURL = achievement.imageURL
        self.rarity = achievement.rarity
        self.xpReward = achievement.xpReward
    }
}
