//
//  UserService.swift
//  Heritage Explorer
//
//  Business logic for user operations
//

import Foundation

class UserService: UserServiceProtocol {
    
    private let repository: UserRepositoryProtocol
    
    init(repository: UserRepositoryProtocol) {
        self.repository = repository
    }
    
    // MARK: - Create User
    
    func createUser(_ user: User) async throws {
        try await repository.create(user)
    }
    
    // MARK: - Get User
    
    func getUser(id: String) async throws -> User {
        return try await repository.get(id: id)
    }
    
    // MARK: - Update User
    
    func updateUser(_ user: User) async throws {
        try await repository.update(user)
    }
    
    // MARK: - Update User Stats
    
    func updateUserStats(userId: String, stats: UserStats) async throws {
        var user = try await repository.get(id: userId)
        user.stats = stats
        try await repository.update(user)
    }
    
    // MARK: - Add Achievement
    
    func addAchievement(userId: String, achievementId: String) async throws {
        var user = try await repository.get(id: userId)
        
        if !user.achievementsIDs.contains(achievementId) {
            user.achievementsIDs.append(achievementId)
            try await repository.update(user)
        }
    }
    
    // MARK: - Like Post
    
    func likePost(userId: String, postId: String) async throws {
        var user = try await repository.get(id: userId)
        
        if !user.likedPostIDs.contains(postId) {
            user.likedPostIDs.append(postId)
            try await repository.update(user)
        }
    }
    
    // MARK: - Unlike Post
    
    func unlikePost(userId: String, postId: String) async throws {
        var user = try await repository.get(id: userId)
        
        if let index = user.likedPostIDs.firstIndex(of: postId) {
            user.likedPostIDs.remove(at: index)
            try await repository.update(user)
        }
    }
    
    // MARK: - Calculate Level and XP
    
    func addXP(userId: String, amount: Int) async throws -> (leveledUp: Bool, newLevel: Int) {
        var user = try await repository.get(id: userId)
        let oldLevel = user.stats.level
        
        user.stats.currentXP += amount
        
        // Level up logic
        while user.stats.currentXP >= xpRequiredForLevel(user.stats.level + 1) {
            user.stats.level += 1
            user.stats.currentTitle = titleForLevel(user.stats.level)
        }
        
        try await repository.update(user)
        
        return (leveledUp: user.stats.level > oldLevel, newLevel: user.stats.level)
    }
    
    // MARK: - Helper Functions
    
    private func xpRequiredForLevel(_ level: Int) -> Int {
        // Progressive XP requirement: level * 100
        return level * 100
    }
    
    private func titleForLevel(_ level: Int) -> String {
        switch level {
        case 1...5: return "Beginner Explorer"
        case 6...10: return "Curious Traveler"
        case 11...15: return "Seasoned Adventurer"
        case 16...20: return "Expert Navigator"
        case 21...30: return "Master Explorer"
        case 31...40: return "Legendary Wayfarer"
        default: return "Heritage Guardian"
        }
    }
}