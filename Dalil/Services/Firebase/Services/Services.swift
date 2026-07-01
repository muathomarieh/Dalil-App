//
//  PlaceService.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//


//
//  Services.swift
//  Heritage Explorer
//
//  Implementations of remaining services
//

import Foundation
import FirebaseStorage

// MARK: - Place Service

class PlaceService: PlaceServiceProtocol {
    
    private let repository: PlaceRepositoryProtocol
    
    init(repository: PlaceRepositoryProtocol) {
        self.repository = repository
    }
    
    func getAllPlaces() async throws -> [Place] {
        return try await repository.getAll()
    }
    
    func getPlace(id: String) async throws -> Place {
        return try await repository.get(id: id)
    }
    
    func getPlacesByCategory(_ category: PlaceCategory) async throws -> [Place] {
        return try await repository.getByCategory(category)
    }
    
    func searchPlaces(query: String) async throws -> [Place] {
        return try await repository.search(query: query)
    }
    
    func getTrendingPlaces() async throws -> [Place] {
        let allPlaces = try await repository.getAll()
        // Sort by rating and review count
        return allPlaces.sorted { place1, place2 in
            let score1 = place1.rating * Double(place1.reviewCount)
            let score2 = place2.rating * Double(place2.reviewCount)
            return score1 > score2
        }
    }
    
    func updatePlaceRating(placeId: String, newRating: Double, reviewCount: Int) async throws {
        var place = try await repository.get(id: placeId)
        place.rating = newRating
        place.reviewCount = reviewCount
        try await repository.update(place)
    }
}

// MARK: - Post Service

class PostService: PostServiceProtocol {
    
    private let repository: PostRepositoryProtocol
    
    init(repository: PostRepositoryProtocol) {
        self.repository = repository
    }
    
    func createPost(_ post: Post) async throws -> String {
        return try await repository.create(post)
    }
    
    func getPost(id: String) async throws -> Post {
        return try await repository.get(id: id)
    }
    
    func getAllPosts() async throws -> [Post] {
        return try await repository.getAll()
    }
    
    func getUserPosts(userId: String) async throws -> [Post] {
        return try await repository.getByUser(userId: userId)
    }
    
    func getPlacePosts(placeId: String) async throws -> [Post] {
        return try await repository.getByPlace(placeId: placeId)
    }
    
    func updatePost(_ post: Post) async throws {
        try await repository.update(post)
    }
    
    func deletePost(id: String) async throws {
        try await repository.delete(id: id)
    }
    
    func likePost(postId: String) async throws {
        var post = try await repository.get(id: postId)
        post.likesCount += 1
        try await repository.update(post)
    }
    
    func unlikePost(postId: String) async throws {
        var post = try await repository.get(id: postId)
        post.likesCount = max(0, post.likesCount - 1)
        try await repository.update(post)
    }
}

// MARK: - Achievement Service

class AchievementService: AchievementServiceProtocol {
    
    private let repository: AchievementRepositoryProtocol
    
    init(repository: AchievementRepositoryProtocol) {
        self.repository = repository
    }
    
    func getAllAchievements() async throws -> [Achievement] {
        return try await repository.getAll()
    }
    
    func getAchievement(id: String) async throws -> Achievement {
        return try await repository.get(id: id)
    }
    
    func getUserAchievements(achievementIds: [String]) async throws -> [Achievement] {
        return try await repository.getMultiple(ids: achievementIds)
    }
    
    func checkAndAwardAchievements(for user: User) async throws -> [Achievement] {
        var newAchievements: [Achievement] = []
        let allAchievements = try await repository.getAll()
        
        for achievement in allAchievements {
            // Skip if user already has this achievement
            guard !user.achievementsIDs.contains(achievement.id ?? "") else { continue }
            
            // Check achievement conditions
            if shouldAwardAchievement(achievement, to: user) {
                newAchievements.append(achievement)
            }
        }
        
        return newAchievements
    }
    
    private func shouldAwardAchievement(_ achievement: Achievement, to user: User) -> Bool {
        // This would contain your achievement logic
        // Example: "Visit 5 places" achievement
        if achievement.title.contains("5 places") && user.stats.placesVisited >= 5 {
            return true
        }
        
        // Example: "Reach level 10" achievement
        if achievement.title.contains("Level 10") && user.stats.level >= 10 {
            return true
        }
        
        return false
    }
}

// MARK: - Storage Service

class StorageService: StorageServiceProtocol {
    
    private let storage = Storage.storage()
    
    func uploadImage(_ imageData: Data, path: String) async throws -> String {
        let storageRef = storage.reference().child(path)
        
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        
        _ = try await storageRef.putDataAsync(imageData, metadata: metadata)
        let downloadURL = try await storageRef.downloadURL()
        
        return downloadURL.absoluteString
    }
    
    func uploadImages(_ imageDatas: [Data], basePath: String) async throws -> [String] {
        var urls: [String] = []
        
        for (index, imageData) in imageDatas.enumerated() {
            let path = "\(basePath)/image_\(index)_\(UUID().uuidString).jpg"
            let url = try await uploadImage(imageData, path: path)
            urls.append(url)
        }
        
        return urls
    }
    
    func deleteImage(url: String) async throws {
        let storageRef = storage.reference(forURL: url)
        try await storageRef.delete()
    }
}