//
//  ReviewsViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// The Reviews tab of a place: the signed-in user's own review, everyone else's (paged, newest
/// first) and the write / edit / delete flow. The average and count live on `Place` (server-derived);
/// `onChange` lets the owner reload it after a write.
@MainActor
@Observable
final class ReviewsViewModel {

  // MARK: - Properties
  let placeId: String
  /// Everyone else's reviews; the user's own is `myReview`.
  private(set) var reviews: [Review] = []
  private(set) var myReview: Review?
  private(set) var hasLoaded = false
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  private(set) var errorMessage: String?
  private var nextCursor: String?

  // Editor
  var isEditorPresented = false
  var draft = ReviewDraft(rating: 0, text: "")
  var editorError: String?
  private(set) var isSaving = false
  private(set) var isDeleting = false
  /// A review written by the guide, waiting for the user's own review to load.
  private var guideDraft: AgentReviewDraft?

  /// Called after a review was saved or deleted (the place's rating and count changed).
  var onChange: (() async -> Void)?

  var hasMore: Bool { nextCursor != nil }
  var isEmpty: Bool { hasLoaded && myReview == nil && reviews.isEmpty }
  var remainingCharacters: Int { ReviewDraft.maxTextLength - draft.text.count }

  var canSave: Bool {
    ReviewDraft.ratingRange.contains(draft.rating) && remainingCharacters >= 0 && !isSaving
  }

  // MARK: - Dependencies
  private let reviewService: ReviewServiceProtocol

  // MARK: - Init
  init(placeId: String, reviewService: ReviewServiceProtocol) {
    self.placeId = placeId
    self.reviewService = reviewService
  }

  // MARK: - Load
  func load() async {
    guard !hasLoaded, !isLoading else { return }
    await refresh()
  }

  func refresh() async {
    isLoading = true
    errorMessage = nil
    do {
      async let mine = reviewService.getMyReview(placeId: placeId)
      async let page = reviewService.getReviews(placeId: placeId, cursor: nil)
      let (myReview, firstPage) = try await (mine, page)
      self.myReview = myReview
      reviews = firstPage.items.filter { $0.id != myReview?.id }
      nextCursor = firstPage.nextCursor
      hasLoaded = true
      openGuideDraft()
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }

  /// Next page; call when the last row appears.
  func loadMore() async {
    guard let cursor = nextCursor, !isLoadingMore, !isLoading else { return }
    isLoadingMore = true
    do {
      let page = try await reviewService.getReviews(placeId: placeId, cursor: cursor)
      let known = Set(reviews.map(\.id)).union([myReview?.id].compactMap { $0 })
      reviews += page.items.filter { !known.contains($0.id) }
      nextCursor = page.nextCursor
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoadingMore = false
  }

  // MARK: - Write
  /// Opens the editor, prefilled with the user's review when there is one.
  func startWriting() {
    draft = myReview.map { ReviewDraft(rating: $0.rating, text: $0.text) } ?? ReviewDraft(rating: 0, text: "")
    editorError = nil
    isEditorPresented = true
  }

  /// Opens the editor with a review the guide wrote. What the user didn't mention (stars or text) stays
  /// as it is in the open editor or in the review they already have.
  func startWriting(from draft: AgentReviewDraft) async {
    guideDraft = draft
    if hasLoaded {
      openGuideDraft()
    } else {
      await load()
    }
  }

  private func openGuideDraft() {
    guard let guideDraft else { return }
    self.guideDraft = nil
    if !isEditorPresented { startWriting() }
    if let rating = guideDraft.rating { draft.rating = rating }
    if !guideDraft.text.isEmpty { draft.text = guideDraft.text }
  }

  /// Creates or updates the user's review. Returns `true` when saved (the editor can close).
  @discardableResult
  func save() async -> Bool {
    guard canSave else { return false }
    isSaving = true
    editorError = nil
    defer { isSaving = false }
    do {
      myReview = try await reviewService.saveReview(placeId: placeId, draft, existing: myReview)
      reviews.removeAll { $0.id == myReview?.id }
      isEditorPresented = false
      await onChange?()
      return true
    } catch {
      editorError = error.localizedDescription
      return false
    }
  }

  func deleteMyReview() async {
    guard let myReview, !isDeleting else { return }
    isDeleting = true
    defer { isDeleting = false }
    do {
      try await reviewService.deleteReview(id: myReview.id)
      self.myReview = nil
      await onChange?()
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func dismissError() {
    errorMessage = nil
  }
}
