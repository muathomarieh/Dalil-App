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
  /// Stored with the author as written; `view(of:)` resolves the current profile.
  var reviews: [Review] = []
  /// Stored with the author as written; a post's `commentsCount` is derived from these.
  var comments: [PostComment] = []
  /// userId → placeId → first Photo Challenge success
  var photoChallengeCompletions: [String: [String: Date]] = [:]

  /// The places the app covers; "all places" achievements mean these (as in the migrations).
  static let coveredPlaceSlugs: Set<String> = ["petra", "qusayr-amra", "qasr-kharana"]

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
    post.commentsCount = comments.count { $0.postId == post.id }
    if let author = users[post.author.id] {
      post = post.with(author: author.summary)
    }
    return post
  }

  /// A review with its author's current profile.
  func view(of review: Review) -> Review {
    guard let author = users[review.author.id] else { return review }
    return Review(id: review.id, placeId: review.placeId, author: author.summary, rating: review.rating,
                  text: review.text, createdAt: review.createdAt, updatedAt: review.updatedAt)
  }

  /// A comment with its author's current profile.
  func view(of comment: PostComment) -> PostComment {
    guard let author = users[comment.author.id] else { return comment }
    return PostComment(id: comment.id, postId: comment.postId, author: author.summary, text: comment.text,
                       createdAt: comment.createdAt)
  }

  /// Mirrors `private.grant_achievement_by_slug` + the XP triggers: grants once, credits the reward,
  /// levels up (level L+1 at (L+1) × 100 XP) and grants `level-5` on the way. Returns what was newly
  /// granted, the requested achievement first; empty when already earned or not in the catalog.
  @discardableResult
  func grantAchievement(_ achievementId: String, to userId: String) -> [Achievement] {
    guard let achievement = achievements.first(where: { $0.id == achievementId }),
          !(earnedAchievementIds[userId] ?? []).contains(achievementId),
          var user = users[userId] else { return [] }
    earnedAchievementIds[userId, default: []].append(achievementId)
    let oldLevel = user.stats.level
    user.stats.currentXP += achievement.xpReward
    while user.stats.currentXP >= user.stats.nextLevelXP {
      user.stats.level += 1
      user.stats.nextLevelXP = (user.stats.level + 1) * 100
    }
    users[userId] = user
    var granted = [achievement]
    if oldLevel < 5, user.stats.level >= 5 {
      granted += grantAchievement("level-5", to: userId)
    }
    return granted
  }

  /// Mirrors the `places_derive_rating` trigger: average rounded to 2 decimals, 0 without reviews.
  func refreshRating(placeId: String) {
    guard let index = places.firstIndex(where: { $0.id == placeId }) else { return }
    let ratings = reviews.filter { $0.placeId == placeId }.map(\.rating)
    places[index].reviewCount = ratings.count
    places[index].rating = ratings.isEmpty ? 0 : (Double(ratings.reduce(0, +)) / Double(ratings.count) * 100).rounded() / 100
  }

  /// Slugs of `placeIds` (sample places use the slug as their id).
  func slugs(of placeIds: some Sequence<String>) -> Set<String> {
    Set(placeIds.compactMap { id in places.first { $0.id == id }.map { $0.slug ?? $0.id } })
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
      likesCount: likesCount, likedByMe: likedByMe, createdAt: createdAt, updatedAt: updatedAt,
      commentsCount: commentsCount
    )
  }
}
