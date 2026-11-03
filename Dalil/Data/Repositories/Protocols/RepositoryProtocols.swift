//
//  UserRepositoryProtocol.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

// MARK: - User Repository Protocol
protocol UserRepositoryProtocol {
    func create(_ user: UserModel) async throws
    func get(id: String) async throws -> UserModel
    func update(_ user: UserModel) async throws
    func delete(id: String) async throws
}

// MARK: - Place Repository Protocol
protocol PlaceRepositoryProtocol {
    func getAll() async throws -> [Place]
    func get(id: String) async throws -> Place
    func getByCategory(_ category: PlaceCategory) async throws -> [Place]
    func search(query: String) async throws -> [Place]
    func update(_ place: Place) async throws
}

// MARK: - Post Repository Protocol
protocol PostRepositoryProtocol {
    func create(_ post: Post) async throws -> String
    func get(id: String) async throws -> Post
    func getAll() async throws -> [Post]
    func getByUser(userId: String) async throws -> [Post]
    func getByPlace(placeId: String) async throws -> [Post]
    func update(_ post: Post) async throws
    func delete(id: String) async throws
}

// MARK: - Achievement Repository Protocol
protocol AchievementRepositoryProtocol {
    func getAll() async throws -> [Achievement]
    func get(id: String) async throws -> Achievement
    func getMultiple(ids: [String]) async throws -> [Achievement]
}

// MARK: - AR Experience Repository Protocol
protocol ARExperienceRepositoryProtocol {
    func getByPlace(placeId: String) async throws -> ARExperience
}

// MARK: - Repository Errors
enum RepositoryError: LocalizedError {
  case invalidData
  case notFound
  case updateFailed
  case deleteFailed
  
  var errorDescription: String? {
    switch self {
    case .invalidData:
      return "Invalid data provided"
    case .notFound:
      return "Resource not found"
    case .updateFailed:
      return "Update operation failed"
    case .deleteFailed:
      return "Delete operation failed"
    }
  }
}
