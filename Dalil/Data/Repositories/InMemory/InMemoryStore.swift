//
//  InMemoryStore.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Shared state behind every in-memory repository, so auth, users, posts and likes stay consistent —
/// the same role the database plays for the API repositories. Data lives only for the app session.
@MainActor
final class InMemoryStore {

  // MARK: - Properties
  var users: [String: UserModel] = [:]
  var currentUserId: String?
  var places: [Place]
  var arExperiences: [ARExperience]
  var achievements: [Achievement]
  /// userId → earned achievement ids
  var earnedAchievementIds: [String: [String]] = [:]
  /// Stored without viewer-specific state; `likesCount` / `likedByMe` are derived from `likes`.
  var posts: [Post] = []
  /// postId → ids of users who liked it
  var likes: [String: Set<String>] = [:]
  /// Reports sent from Settings → Report a Bug, with the sender's id.
  var bugReports: [(userId: String, draft: BugReportDraft)] = []

  var currentUser: UserModel? {
    currentUserId.flatMap { users[$0] }
  }

  // MARK: - Init
  init(places: [Place] = [], arExperiences: [ARExperience] = [], achievements: [Achievement] = []) {
    self.places = places
    self.arExperiences = arExperiences
    self.achievements = achievements
  }

  // MARK: - Helpers

  func requireCurrentUser() throws -> UserModel {
    guard let currentUser else { throw DataError.unauthorized }
    return currentUser
  }

  /// A post as seen by the current user.
  func view(of post: Post) -> Post {
    var post = post
    let likers = likes[post.id] ?? []
    post.likesCount = likers.count
    post.likedByMe = currentUserId.map(likers.contains) ?? false
    if let author = users[post.author.id] {
      post = post.with(author: author.summary)
    }
    return post
  }

  /// Offset-based stand-in for the server's keyset cursor.
  static func paginate<T: Sendable>(_ items: [T], cursor: String?, limit: Int) -> Page<T> {
    let start = cursor.flatMap(Int.init) ?? 0
    guard start < items.count else { return .empty }
    let end = min(start + max(limit, 1), items.count)
    return Page(items: Array(items[start..<end]), nextCursor: end < items.count ? String(end) : nil)
  }
}

private extension Post {
  func with(author: UserSummary) -> Post {
    Post(
      id: id, author: author, title: title, text: text, hashtags: hashtags, category: category,
      placeId: placeId, placeName: placeName, location: location, imageURLs: imageURLs,
      likesCount: likesCount, likedByMe: likedByMe, createdAt: createdAt, updatedAt: updatedAt
    )
  }
}
