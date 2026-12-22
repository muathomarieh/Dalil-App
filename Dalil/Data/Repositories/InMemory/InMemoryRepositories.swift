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
    let reviewedPlaceIds = store.reviews.filter { $0.author.id == user.id }.map(\.placeId)
    store.reviews.removeAll { $0.author.id == user.id }
    reviewedPlaceIds.forEach(store.refreshRating(placeId:))
    store.photoChallengeCompletions[user.id] = nil
    store.currentUserId = nil
  }

  func summary(id: String) async throws -> UserSummary {
    guard let user = store.users[id] else { throw DataError.notFound }
    return user.summary
  }

  func profile(id: String) async throws -> PublicProfile {
    _ = try store.requireCurrentUser()
    guard let user = store.users[id] else { throw DataError.notFound }
    return PublicProfile(id: user.id, displayName: user.displayName, bio: user.bio, avatarURL: user.avatarURL,
                         stats: user.stats, createdAt: user.createdAt)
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
    store.comments.removeAll { $0.postId == id }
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
    return try await earned(by: user.id)
  }

  func earned(by userId: String) async throws -> [Achievement] {
    _ = try store.requireCurrentUser()
    let earned = Set(store.earnedAchievementIds[userId] ?? [])
    return store.achievements.filter { earned.contains($0.id) }
  }
}

// MARK: - Photo Challenge Repository
/// Mirrors `rpc/complete_photo_challenge`: the first success per place grants `photo-challenge-<slug>`
/// (its XP is the reward), the third covered place also `photo-challenge-all`.
final class InMemoryPhotoChallengeRepository: PhotoChallengeRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func complete(placeId: String) async throws -> PhotoChallengeReward {
    let user = try store.requireCurrentUser()
    guard let place = store.places.first(where: { $0.id == placeId }) else { throw DataError.notFound }
    if let completedAt = store.photoChallengeCompletions[user.id]?[placeId] {
      return PhotoChallengeReward(alreadyCompleted: true, xpAwarded: 0, completedAt: completedAt, unlockedAchievements: [])
    }

    let now = Date()
    store.photoChallengeCompletions[user.id, default: [:]][placeId] = now
    let challengeId = "photo-challenge-\(place.slug ?? place.id)"
    var granted = store.grantAchievement(challengeId, to: user.id)
    let completedSlugs = store.slugs(of: (store.photoChallengeCompletions[user.id] ?? [:]).keys)
    if completedSlugs.isSuperset(of: InMemoryStore.coveredPlaceSlugs) {
      granted += store.grantAchievement("photo-challenge-all", to: user.id)
    }
    return PhotoChallengeReward(
      alreadyCompleted: false,
      xpAwarded: granted.first { $0.id == challengeId }?.xpReward ?? 0,
      completedAt: now,
      unlockedAchievements: granted.filter { $0.id != challengeId }
    )
  }
}

// MARK: - Review Repository
/// Mirrors `place_reviews`: one per user and place, author-only edits, the place's rating derived,
/// `first-review` / `review-all-places` granted on create.
final class InMemoryReviewRepository: ReviewRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func list(placeId: String, cursor: String?, limit: Int) async throws -> Page<Review> {
    let reviews = store.reviews
      .filter { $0.placeId == placeId }
      .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
      .map(store.view(of:))
    return InMemoryStore.paginate(reviews, cursor: cursor, limit: limit)
  }

  func mine(placeId: String) async throws -> Review? {
    let user = try store.requireCurrentUser()
    return store.reviews.first { $0.placeId == placeId && $0.author.id == user.id }.map(store.view(of:))
  }

  func create(placeId: String, _ draft: ReviewDraft) async throws -> Review {
    let user = try store.requireCurrentUser()
    guard store.places.contains(where: { $0.id == placeId }) else { throw DataError.notFound }
    guard !store.reviews.contains(where: { $0.placeId == placeId && $0.author.id == user.id }) else { throw DataError.conflict }
    let now = Date()
    let review = Review(id: UUID().uuidString.lowercased(), placeId: placeId, author: user.summary,
                        rating: draft.rating, text: draft.text, createdAt: now, updatedAt: now)
    store.reviews.append(review)
    store.refreshRating(placeId: placeId)

    store.grantAchievement("first-review", to: user.id)
    let reviewedSlugs = store.slugs(of: store.reviews.filter { $0.author.id == user.id }.map(\.placeId))
    if reviewedSlugs.isSuperset(of: InMemoryStore.coveredPlaceSlugs) {
      store.grantAchievement("review-all-places", to: user.id)
    }
    return store.view(of: review)
  }

  func update(id: String, _ draft: ReviewDraft) async throws -> Review {
    let index = try ownedReviewIndex(id: id)
    store.reviews[index].rating = draft.rating
    store.reviews[index].text = draft.text
    store.reviews[index].updatedAt = Date()
    store.refreshRating(placeId: store.reviews[index].placeId)
    return store.view(of: store.reviews[index])
  }

  func delete(id: String) async throws {
    let index = try ownedReviewIndex(id: id)
    let placeId = store.reviews[index].placeId
    store.reviews.remove(at: index)
    store.refreshRating(placeId: placeId)
  }

  // MARK: - Helpers
  /// Like RLS: someone else's review is simply not found.
  private func ownedReviewIndex(id: String) throws -> Int {
    let user = try store.requireCurrentUser()
    guard let index = store.reviews.firstIndex(where: { $0.id == id && $0.author.id == user.id }) else {
      throw DataError.notFound
    }
    return index
  }
}

// MARK: - Post Comment Repository
final class InMemoryPostCommentRepository: PostCommentRepositoryProtocol {

  private let store: InMemoryStore

  init(store: InMemoryStore) {
    self.store = store
  }

  func list(postId: String, cursor: String?, limit: Int) async throws -> Page<PostComment> {
    let comments = store.comments
      .filter { $0.postId == postId }
      .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
      .map(store.view(of:))
    return InMemoryStore.paginate(comments, cursor: cursor, limit: limit)
  }

  func create(postId: String, text: String) async throws -> PostComment {
    let user = try store.requireCurrentUser()
    guard store.posts.contains(where: { $0.id == postId }) else { throw DataError.notFound }
    let comment = PostComment(id: UUID().uuidString.lowercased(), postId: postId, author: user.summary,
                              text: text, createdAt: Date())
    store.comments.append(comment)
    return store.view(of: comment)
  }

  /// Like RLS: the comment's author or the post's author (there are no admins in memory); for anyone
  /// else it is not found.
  func delete(id: String) async throws {
    let user = try store.requireCurrentUser()
    guard let index = store.comments.firstIndex(where: { $0.id == id }) else { throw DataError.notFound }
    let comment = store.comments[index]
    let postAuthorId = store.posts.first { $0.id == comment.postId }?.author.id
    guard comment.author.id == user.id || postAuthorId == user.id else {
      throw DataError.notFound
    }
    store.comments.remove(at: index)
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

  func recordView(experienceId: String) async throws -> Bool {
    let user = try store.requireCurrentUser()
    guard store.arExperiences.contains(where: { $0.id == experienceId }) else { throw DataError.notFound }
    return !store.grantAchievement("first-ar", to: user.id).isEmpty
  }
}

// MARK: - Upload Repository
/// Writes images to the temporary directory and returns their file URL.
final class InMemoryUploadRepository: UploadRepositoryProtocol {

  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String {
    guard image.data.count <= ImageUpload.maxBytes else {
      throw DataError.validation(reason: String(localized: "Images must be 10 MB or smaller."))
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
