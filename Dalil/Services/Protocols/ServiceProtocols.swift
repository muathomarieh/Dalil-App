//
//  AuthenticationServiceProtocol.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//


import Foundation
import RealityKit

// MARK: - Authentication Service Protocol
protocol AuthenticationServiceProtocol {
    func signInWithGoogle() async throws -> UserModel
    func signInWithEmail(email: String, password: String) async throws -> UserModel
    func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel
    func signOut() throws
    func getCurrentUser() -> AuthUser?
    func listenToAuthState(completion: @escaping (AuthUser?) -> Void)
}

// MARK: - User Service Protocol
protocol UserServiceProtocol {
    func createUser(_ user: UserModel) async throws
    func getUser(id: String) async throws -> UserModel
    func updateUser(_ user: UserModel) async throws
    func updateUserStats(userId: String, stats: UserStats) async throws
    func addAchievement(userId: String, achievementId: String) async throws
    func likePost(userId: String, postId: String) async throws
    func unlikePost(userId: String, postId: String) async throws
}

// MARK: - Place Service Protocol
protocol PlaceServiceProtocol {
    func getAllPlaces() async throws -> [Place]
    func getPlace(id: String) async throws -> Place
    func getPlacesByCategory(_ category: PlaceCategory) async throws -> [Place]
    func searchPlaces(query: String) async throws -> [Place]
    func getTrendingPlaces() async throws -> [Place]
    func updatePlaceRating(placeId: String, newRating: Double, reviewCount: Int) async throws
}

// MARK: - Post Service Protocol
protocol PostServiceProtocol {
    func createPost(_ post: Post) async throws -> String
    func getPost(id: String) async throws -> Post
    func getAllPosts() async throws -> [Post]
    func getUserPosts(userId: String) async throws -> [Post]
    func getPlacePosts(placeId: String) async throws -> [Post]
    func updatePost(_ post: Post) async throws
    func deletePost(id: String) async throws
    func likePost(postId: String) async throws
    func unlikePost(postId: String) async throws
}

// MARK: - Achievement Service Protocol
protocol AchievementServiceProtocol {
    func getAllAchievements() async throws -> [Achievement]
    func getAchievement(id: String) async throws -> Achievement
    func getUserAchievements(achievementIds: [String]) async throws -> [Achievement]
    ///func checkAndAwardAchievements(for user: User) async throws -> [Achievement]
}

// MARK: - Storage Service Protocol
protocol StorageServiceProtocol {
    func uploadImage(_ imageData: Data, path: String) async throws -> String
    func uploadImages(_ imageDatas: [Data], basePath: String) async throws -> [String]
    func deleteImage(url: String) async throws
}

// MARK: - AR Experience Service Protocol
protocol ARExperienceServiceProtocol {
    func getExperience(placeId: String) async throws -> ARExperience
}

// MARK: - AR Model Loader Protocol
protocol ARModelLoaderProtocol {
    /// Returns a ready-to-display entity, scaled so its longest side equals `experience.initialSize`
    func loadModel(for experience: ARExperience) async throws -> ModelEntity
}

// MARK: - AR Capability Protocol
protocol ARCapabilityProviding {
    var isWorldTrackingSupported: Bool { get }
}

// MARK: - Auth Errors
enum AuthError: LocalizedError {
  case invalidConfiguration
  case notAvailable
  case invalidCredentials
  case userNotFound
  case weakPassword
  case emailAlreadyInUse
  case invalidEmail
  
  var errorDescription: String? {
    switch self {
    case .invalidConfiguration:
      return "Authentication configuration is invalid"
    case .notAvailable:
      return "This sign-in method is not available yet"
    case .invalidCredentials:
      return "Invalid email or password"
    case .userNotFound:
      return "User not found"
    case .weakPassword:
      return "Password is too weak"
    case .emailAlreadyInUse:
      return "Email is already in use"
    case .invalidEmail:
      return "Email is invalid"
    }
  }
}
