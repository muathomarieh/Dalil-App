//
//  InMemoryRepositories.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

// In-memory data layer for previews, tests, and as the offline fallback when Supabase is not configured.
// Every repository reads and writes the shared `InMemoryStore`.

// MARK: - User Repository
final class InMemoryUserRepository: UserRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func me() async throws -> UserModel {
    try store.requireCurrentUser()
  }

  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel {
    var user = try store.requireCurrentUser()
    if let displayName = update.displayName { user.displayName = displayName }
    if let bio = update.bio { user.bio = bio }
    if let avatarURL = update.avatarURL { user.avatarURL = avatarURL }
    if let settings = update.settings { user.settings = settings }
    user.updatedAt = Date()
    store.users[user.id] = user
    return user
  }

  func deleteMe() async throws {
    let user = try store.requireCurrentUser()
    store.users[user.id] = nil
    store.earnedAchievementIds[user.id] = nil
    store.posts.removeAll { $0.author.id == user.id }
    for postId in store.likes.keys {
      store.likes[postId]?.remove(user.id)
    }
    store.currentUserId = nil
  }

  func summary(id: String) async throws -> UserSummary {
    guard let user = store.users[id] else { throw DataError.notFound }
    return user.summary
  }
}

// MARK: - Place Repository
final class InMemoryPlaceRepository: PlaceRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func list(category: PlaceCategory?, query: String?, cursor: String?, limit: Int) async throws -> Page<Place> {
    var places = store.places.sorted { $0.rating > $1.rating }
    if let category {
      places = places.filter { $0.category == category }
    }
    if let query, !query.isEmpty {
      places = places.filter {
        $0.name.localizedCaseInsensitiveContains(query) ||
        $0.description.localizedCaseInsensitiveContains(query) ||
        $0.location.city.localizedCaseInsensitiveContains(query)
      }
    }
    return InMemoryStore.paginate(places, cursor: cursor, limit: limit)
  }

  func trending(limit: Int) async throws -> [Place] {
    let sorted = store.places.sorted { $0.rating * Double($0.reviewCount) > $1.rating * Double($1.reviewCount) }
    return Array(sorted.prefix(limit))
  }

  func get(id: String) async throws -> Place {
    guard let place = store.places.first(where: { $0.id == id }) else { throw DataError.notFound }
    return place
  }
}

// MARK: - Post Repository
final class InMemoryPostRepository: PostRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  /// Mimics the server: prefix search over title / hashtags / text, `trending` = most liked first.
  func list(_ filter: PostFilter, cursor: String?, limit: Int) async throws -> Page<Post> {
    let terms = (filter.query ?? "")
      .lowercased()
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
    let posts = store.posts
      .filter { post in
        (filter.category == nil || post.category == filter.category) &&
        (filter.placeId == nil || post.placeId == filter.placeId) &&
        (filter.authorId == nil || post.author.id == filter.authorId) &&
        Self.matches(post, terms: terms)
      }
      .map(store.view(of:))
      .sorted { lhs, rhs in
        if filter.sort == .trending, lhs.likesCount != rhs.likesCount { return lhs.likesCount > rhs.likesCount }
        return (lhs.createdAt, lhs.id) > (rhs.createdAt, rhs.id)
      }
    return InMemoryStore.paginate(posts, cursor: cursor, limit: limit)
  }

  private static func matches(_ post: Post, terms: [String]) -> Bool {
    guard !terms.isEmpty else { return true }
    let words = ([post.title ?? "", post.text] + post.hashtags)
      .joined(separator: " ")
      .lowercased()
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
    return terms.allSatisfy { term in words.contains { $0.hasPrefix(term) } }
  }

  func get(id: String) async throws -> Post {
    guard let post = store.posts.first(where: { $0.id == id }) else { throw DataError.notFound }
    return store.view(of: post)
  }

  func create(_ draft: PostDraft) async throws -> Post {
    let author = try store.requireCurrentUser()
    let now = Date()
    let post = Post(
      id: UUID().uuidString.lowercased(),
      author: author.summary,
      title: draft.title,
      text: draft.text,
      hashtags: draft.hashtags,
      category: draft.category,
      placeId: draft.placeId,
      placeName: draft.placeId.flatMap { id in store.places.first { $0.id == id }?.name },
      location: draft.location,
      imageURLs: draft.imageURLs,
      likesCount: 0,
      likedByMe: false,
      createdAt: now,
      updatedAt: now
    )
    store.posts.append(post)
    return post
  }

  func update(id: String, _ update: PostUpdate) async throws -> Post {
    let index = try ownedPostIndex(id: id)
    var post = store.posts[index]
    if let title = update.title { post.title = title }
    if let text = update.text { post.text = text }
    if let hashtags = update.hashtags { post.hashtags = hashtags }
    if let category = update.category { post.category = category }
    if let location = update.location { post.location = location }
    post.updatedAt = Date()
    store.posts[index] = post
    return store.view(of: post)
  }

  func delete(id: String) async throws {
    let index = try ownedPostIndex(id: id)
    store.posts.remove(at: index)
    store.likes[id] = nil
  }

  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState {
    let user = try store.requireCurrentUser()
    guard store.posts.contains(where: { $0.id == postId }) else { throw DataError.notFound }

    var likers = store.likes[postId] ?? []
    if liked {
      likers.insert(user.id)
    } else {
      likers.remove(user.id)
    }
    store.likes[postId] = likers
    return PostLikeState(likesCount: likers.count, likedByMe: liked)
  }

  // MARK: - Helpers
  private func ownedPostIndex(id: String) throws -> Int {
    let user = try store.requireCurrentUser()
    guard let index = store.posts.firstIndex(where: { $0.id == id }) else { throw DataError.notFound }
    guard store.posts[index].author.id == user.id else { throw DataError.forbidden }
    return index
  }
}

// MARK: - Achievement Repository
final class InMemoryAchievementRepository: AchievementRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func getAll() async throws -> [Achievement] {
    store.achievements
  }

  func mine() async throws -> [Achievement] {
    let user = try store.requireCurrentUser()
    let earned = Set(store.earnedAchievementIds[user.id] ?? [])
    return store.achievements.filter { earned.contains($0.id) }
  }
}

// MARK: - Bug Report Repository
final class InMemoryBugReportRepository: BugReportRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func submit(_ draft: BugReportDraft) async throws {
    let user = try store.requireCurrentUser()
    store.bugReports.append((user.id, draft))
  }
}

// MARK: - AR Experience Repository
final class InMemoryARExperienceRepository: ARExperienceRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func getByPlace(placeId: String) async throws -> ARExperience {
    guard let experience = store.arExperiences.first(where: { $0.placeId == placeId }) else { throw DataError.notFound }
    return experience
  }
}

// MARK: - Upload Repository
/// Writes images to the temporary directory and returns their file URL.
final class InMemoryUploadRepository: UploadRepositoryProtocol {

  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String {
    guard image.data.count <= ImageUpload.maxBytes else {
      throw DataError.validation(reason: "Images must be 10 MB or smaller.")
    }
    let fileURL = FileManager.default.temporaryDirectory
      .appending(path: "uploads/\(kind.rawValue)/\(UUID().uuidString).img")
    do {
      try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try image.data.write(to: fileURL)
    } catch {
      throw DataError.server
    }
    return fileURL.absoluteString
  }
}
