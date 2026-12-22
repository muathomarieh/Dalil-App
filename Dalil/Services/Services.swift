//
//  Services.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

// MARK: - Place Service

final class PlaceService: PlaceServiceProtocol {

  private let repository: PlaceRepositoryProtocol

  init(repository: PlaceRepositoryProtocol) {
    self.repository = repository
  }

  func getPlaces(category: PlaceCategory?, query: String?, cursor: String?) async throws -> Page<Place> {
    let query = query?.trimmingCharacters(in: .whitespacesAndNewlines)
    return try await repository.list(category: category, query: query?.isEmpty == true ? nil : query, cursor: cursor, limit: Page<Place>.defaultLimit)
  }

  func getPlace(id: String) async throws -> Place {
    try await repository.get(id: id)
  }

  func getTrendingPlaces(limit: Int) async throws -> [Place] {
    try await repository.trending(limit: limit)
  }
}

// MARK: - Post Service

final class PostService: PostServiceProtocol {

  private let repository: PostRepositoryProtocol
  private let uploads: UploadRepositoryProtocol

  init(repository: PostRepositoryProtocol, uploads: UploadRepositoryProtocol) {
    self.repository = repository
    self.uploads = uploads
  }

  func getPosts(_ filter: PostFilter, cursor: String?) async throws -> Page<Post> {
    try await repository.list(filter, cursor: cursor, limit: Page<Post>.defaultLimit)
  }

  func getPost(id: String) async throws -> Post {
    try await repository.get(id: id)
  }

  func createPost(_ draft: PostDraft, images: [ImageUpload]) async throws -> Post {
    var draft = draft
    draft.text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
    try validate(draft, imageCount: images.count)

    var imageURLs: [String] = []
    for image in images {
      imageURLs.append(try await uploads.upload(image, kind: .post))
    }
    draft.imageURLs = imageURLs
    return try await repository.create(draft)
  }

  func updatePost(id: String, _ update: PostUpdate) async throws -> Post {
    if let text = update.text, text.count > PostDraft.maxTextLength {
      throw DataError.validation(reason: String(localized: "Posts can be at most \(PostDraft.maxTextLength) characters."))
    }
    return try await repository.update(id: id, update)
  }

  func deletePost(id: String) async throws {
    try await repository.delete(id: id)
  }

  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState {
    try await repository.setLiked(liked, postId: postId)
  }

  // MARK: - Helpers

  /// Mirrors the server rules (docs/API.md §4) so the user gets feedback before any upload starts.
  private func validate(_ draft: PostDraft, imageCount: Int) throws {
    if draft.text.isEmpty && imageCount == 0 {
      throw DataError.validation(reason: String(localized: "Add some text or a photo."))
    }
    if draft.text.count > PostDraft.maxTextLength {
      throw DataError.validation(reason: String(localized: "Posts can be at most \(PostDraft.maxTextLength) characters."))
    }
    if imageCount > PostDraft.maxImages {
      throw DataError.validation(reason: String(localized: "You can attach up to \(PostDraft.maxImages) photos."))
    }
  }
}

// MARK: - Achievement Service

final class AchievementService: AchievementServiceProtocol {

  private let repository: AchievementRepositoryProtocol

  init(repository: AchievementRepositoryProtocol) {
    self.repository = repository
  }

  func getAllAchievements() async throws -> [Achievement] {
    try await repository.getAll()
  }

  func getMyAchievements() async throws -> [Achievement] {
    try await repository.mine()
  }

  func getAchievements(of userId: String) async throws -> [Achievement] {
    try await repository.earned(by: userId)
  }
}

// MARK: - Photo Challenge Service

final class PhotoChallengeService: PhotoChallengeServiceProtocol {

  private let repository: PhotoChallengeRepositoryProtocol

  init(repository: PhotoChallengeRepositoryProtocol) {
    self.repository = repository
  }

  func complete(placeId: String) async throws -> PhotoChallengeReward {
    try await repository.complete(placeId: placeId)
  }
}

// MARK: - Post Comment Service
final class PostCommentService: PostCommentServiceProtocol {

  private let repository: PostCommentRepositoryProtocol

  init(repository: PostCommentRepositoryProtocol) {
    self.repository = repository
  }

  func getComments(postId: String, cursor: String?) async throws -> Page<PostComment> {
    try await repository.list(postId: postId, cursor: cursor, limit: Page<PostComment>.defaultLimit)
  }

  func addComment(postId: String, text: String) async throws -> PostComment {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      throw DataError.validation(reason: String(localized: "Write a comment first."))
    }
    guard text.count <= PostComment.maxTextLength else {
      throw DataError.validation(reason: String(localized: "Comments can be at most \(PostComment.maxTextLength) characters."))
    }
    do {
      return try await repository.create(postId: postId, text: text)
    } catch DataError.notFound {
      throw DataError.validation(reason: String(localized: "This post was deleted."))
    }
  }

  func deleteComment(id: String) async throws {
    try await repository.delete(id: id)
  }
}

// MARK: - Review Service

final class ReviewService: ReviewServiceProtocol {

  private let repository: ReviewRepositoryProtocol

  init(repository: ReviewRepositoryProtocol) {
    self.repository = repository
  }

  func getReviews(placeId: String, cursor: String?) async throws -> Page<Review> {
    try await repository.list(placeId: placeId, cursor: cursor, limit: Page<Review>.defaultLimit)
  }

  func getMyReview(placeId: String) async throws -> Review? {
    try await repository.mine(placeId: placeId)
  }

  func saveReview(placeId: String, _ draft: ReviewDraft, existing: Review?) async throws -> Review {
    var draft = draft
    draft.text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard ReviewDraft.ratingRange.contains(draft.rating) else {
      throw DataError.validation(reason: String(localized: "Pick a rating from 1 to 5 stars."))
    }
    guard draft.text.count <= ReviewDraft.maxTextLength else {
      throw DataError.validation(reason: String(localized: "Reviews can be at most \(ReviewDraft.maxTextLength) characters."))
    }
    if let existing {
      return try await repository.update(id: existing.id, draft)
    }
    do {
      return try await repository.create(placeId: placeId, draft)
    } catch DataError.conflict {
      throw DataError.validation(reason: String(localized: "You already reviewed this place. Pull to refresh and edit your review."))
    }
  }

  func deleteReview(id: String) async throws {
    try await repository.delete(id: id)
  }
}

// MARK: - Bug Report Service
final class BugReportService: BugReportServiceProtocol {

  private let repository: BugReportRepositoryProtocol

  init(repository: BugReportRepositoryProtocol) {
    self.repository = repository
  }

  func submit(_ draft: BugReportDraft) async throws {
    var draft = draft
    draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    draft.description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
    guard BugReportDraft.titleLength.contains(draft.title.count) else {
      throw DataError.validation(reason: String(localized: "Give the problem a short title (at least \(BugReportDraft.titleLength.lowerBound) characters)."))
    }
    guard BugReportDraft.descriptionLength.contains(draft.description.count) else {
      throw DataError.validation(reason: String(localized: "Describe what happened in at least \(BugReportDraft.descriptionLength.lowerBound) characters."))
    }
    try await repository.submit(draft)
  }
}
