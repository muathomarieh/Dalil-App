//
//  RepositoryProtocols.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

// Repositories speak domain models only and throw `DataError`.
// Implementations: `API*Repository` (our server) and `InMemory*Repository` (previews, tests, offline fallback).

// MARK: - User Repository Protocol (§2)
protocol UserRepositoryProtocol: Sendable {
  /// The signed-in user (`GET /me`)
  func me() async throws -> UserModel
  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel
  /// Deletes the signed-in account and everything it owns (`DELETE /me`)
  func deleteMe() async throws
  func summary(id: String) async throws -> UserSummary
}

// MARK: - Place Repository Protocol (§3)
protocol PlaceRepositoryProtocol: Sendable {
  func list(category: PlaceCategory?, query: String?, cursor: String?, limit: Int) async throws -> Page<Place>
  /// Ordered by `rating * reviewCount` desc
  func trending(limit: Int) async throws -> [Place]
  func get(id: String) async throws -> Place
}

// MARK: - AR Experience Repository Protocol (§3)
protocol ARExperienceRepositoryProtocol: Sendable {
  func getByPlace(placeId: String) async throws -> ARExperience
}

// MARK: - Post Repository Protocol (§4)
protocol PostRepositoryProtocol: Sendable {
  func list(_ filter: PostFilter, cursor: String?, limit: Int) async throws -> Page<Post>
  func get(id: String) async throws -> Post
  func create(_ draft: PostDraft) async throws -> Post
  func update(id: String, _ update: PostUpdate) async throws -> Post
  func delete(id: String) async throws
  /// Idempotent like / unlike; the server owns the count.
  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState
}

// MARK: - Achievement Repository Protocol (§2, §5)
protocol AchievementRepositoryProtocol: Sendable {
  func getAll() async throws -> [Achievement]
  /// Achievements earned by the signed-in user (`GET /me/achievements`)
  func mine() async throws -> [Achievement]
}

// MARK: - Upload Repository Protocol (§6)
protocol UploadRepositoryProtocol: Sendable {
  /// Uploads the bytes (two-step `/uploads` flow) and returns the public URL to reference later.
  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String
}

// MARK: - §7 Store
// Commerce repositories (products, cart, orders, entitlements) are added in their own files
// under `Repositories/Protocols/Commerce/` with matching `API`/`InMemory` implementations.
