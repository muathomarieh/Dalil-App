//
//  InMemoryRepositories.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

// TEMPORARY: in-memory data layer used until the Supabase repositories exist.
// Data lives only for the app session.

// MARK: - User Repository
final class InMemoryUserRepository: UserRepositoryProtocol {

  private var users: [String: UserModel] = [:]

  func create(_ user: UserModel) async throws {
    guard let userId = user.id else { throw RepositoryError.invalidData }
    users[userId] = user
  }

  func get(id: String) async throws -> UserModel {
    guard let user = users[id] else { throw RepositoryError.notFound }
    return user
  }

  func update(_ user: UserModel) async throws {
    guard let userId = user.id, users[userId] != nil else { throw RepositoryError.invalidData }
    var updatedUser = user
    updatedUser.updatedAt = Date()
    users[userId] = updatedUser
  }

  func delete(id: String) async throws {
    users[id] = nil
  }
}

// MARK: - Place Repository
final class InMemoryPlaceRepository: PlaceRepositoryProtocol {

  private var places: [Place]

  init(places: [Place] = []) {
    self.places = places
  }

  func getAll() async throws -> [Place] {
    places.sorted { $0.rating > $1.rating }
  }

  func get(id: String) async throws -> Place {
    guard let place = places.first(where: { $0.id == id }) else { throw RepositoryError.notFound }
    return place
  }

  func getByCategory(_ category: PlaceCategory) async throws -> [Place] {
    try await getAll().filter { $0.category == category }
  }

  func search(query: String) async throws -> [Place] {
    places.filter {
      $0.name.localizedCaseInsensitiveContains(query) ||
      $0.description.localizedCaseInsensitiveContains(query) ||
      $0.location.city.localizedCaseInsensitiveContains(query)
    }
  }

  func update(_ place: Place) async throws {
    guard let index = places.firstIndex(where: { $0.id == place.id }) else { throw RepositoryError.notFound }
    var updatedPlace = place
    updatedPlace.updatedAt = Date()
    places[index] = updatedPlace
  }
}

// MARK: - Post Repository
final class InMemoryPostRepository: PostRepositoryProtocol {

  private var posts: [Post] = []

  func create(_ post: Post) async throws -> String {
    let postId = UUID().uuidString
    var newPost = post
    newPost.id = postId
    posts.append(newPost)
    return postId
  }

  func get(id: String) async throws -> Post {
    guard let post = posts.first(where: { $0.id == id }) else { throw RepositoryError.notFound }
    return post
  }

  func getAll() async throws -> [Post] {
    posts.sorted { $0.createdAt > $1.createdAt }
  }

  func getByUser(userId: String) async throws -> [Post] {
    try await getAll().filter { $0.userId == userId }
  }

  func getByPlace(placeId: String) async throws -> [Post] {
    try await getAll().filter { $0.placeId == placeId }
  }

  func update(_ post: Post) async throws {
    guard let index = posts.firstIndex(where: { $0.id == post.id }) else { throw RepositoryError.notFound }
    var updatedPost = post
    updatedPost.updatedAt = Date()
    posts[index] = updatedPost
  }

  func delete(id: String) async throws {
    posts.removeAll { $0.id == id }
  }
}

// MARK: - Achievement Repository
final class InMemoryAchievementRepository: AchievementRepositoryProtocol {

  private let achievements: [Achievement]

  init(achievements: [Achievement] = []) {
    self.achievements = achievements
  }

  func getAll() async throws -> [Achievement] {
    achievements
  }

  func get(id: String) async throws -> Achievement {
    guard let achievement = achievements.first(where: { $0.id == id }) else { throw RepositoryError.notFound }
    return achievement
  }

  func getMultiple(ids: [String]) async throws -> [Achievement] {
    achievements.filter { ids.contains($0.id ?? "") }
  }
}

// MARK: - AR Experience Repository
final class InMemoryARExperienceRepository: ARExperienceRepositoryProtocol {
  
  private let experiences: [ARExperience]
  
  init(experiences: [ARExperience] = []) {
    self.experiences = experiences
  }
  
  func getByPlace(placeId: String) async throws -> ARExperience {
    guard let experience = experiences.first(where: { $0.placeId == placeId }) else { throw RepositoryError.notFound }
    return experience
  }
}
