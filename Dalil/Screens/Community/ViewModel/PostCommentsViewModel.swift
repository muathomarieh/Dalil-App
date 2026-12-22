//
//  PostCommentsViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

/// The comments sheet of one post: the thread (oldest first, paged), the composer and delete.
/// `onCountChange` reports the post's new comment count so the feed card stays in step.
@MainActor
@Observable
final class PostCommentsViewModel {

  // MARK: - Properties
  let post: Post
  /// The thread as shown: the loaded pages, then comments sent here that no page has brought yet.
  var comments: [PostComment] {
    let loadedIds = Set(loaded.map(\.id))
    return loaded + sent.filter { !loadedIds.contains($0.id) }
  }
  private(set) var hasLoaded = false
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  /// Set when the first page fails; the sheet shows a retry state.
  private(set) var loadError: String?
  /// Non-blocking failures (send, delete, next page) shown as an alert.
  var errorMessage: String?

  // Composer
  var draft = ""
  private(set) var isSending = false
  /// Comments with a delete request in flight.
  private(set) var deletingIds: Set<String> = []

  /// The post's comment count: the server's when opened, then followed by this sheet's adds and deletes.
  private(set) var commentsCount: Int
  var onCountChange: ((Int) -> Void)?

  var hasMore: Bool { nextCursor != nil }
  var isEmpty: Bool { hasLoaded && comments.isEmpty }
  var remainingCharacters: Int { PostComment.maxTextLength - draft.count }

  var canSend: Bool {
    !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && remainingCharacters >= 0 && !isSending
  }

  // MARK: - Dependencies
  private let commentService: PostCommentServiceProtocol
  private let currentUserId: String?

  // MARK: - Private Properties
  private var nextCursor: String?
  /// Pages from the server, oldest first.
  private var loaded: [PostComment] = []
  /// Sent from this sheet. Shown at the end until a page includes them (they are the newest).
  private var sent: [PostComment] = []

  // MARK: - Init
  init(post: Post, currentUserId: String?, commentService: PostCommentServiceProtocol) {
    self.post = post
    self.currentUserId = currentUserId
    self.commentService = commentService
    self.commentsCount = post.commentsCount
  }

  // MARK: - Load
  func load() async {
    guard !hasLoaded, !isLoading else { return }
    await refresh()
  }

  func refresh() async {
    isLoading = true
    loadError = nil
    do {
      let page = try await commentService.getComments(postId: post.id, cursor: nil)
      loaded = page.items
      nextCursor = page.nextCursor
      hasLoaded = true
    } catch is CancellationError {
    } catch {
      if comments.isEmpty {
        loadError = error.localizedDescription
      } else {
        errorMessage = error.localizedDescription
      }
    }
    isLoading = false
  }

  /// Loads the next page when `comment` is the last loaded one.
  func loadMoreIfNeeded(after comment: PostComment) async {
    guard comment.id == comments.last?.id, let cursor = nextCursor, !isLoadingMore, !isLoading else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let page = try await commentService.getComments(postId: post.id, cursor: cursor)
      let known = Set(loaded.map(\.id))
      loaded += page.items.filter { !known.contains($0.id) }
      nextCursor = page.nextCursor
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Actions

  /// Posts the draft. Returns `true` when sent (the composer is cleared).
  @discardableResult
  func send() async -> Bool {
    guard canSend else { return false }
    isSending = true
    defer { isSending = false }
    do {
      let comment = try await commentService.addComment(postId: post.id, text: draft)
      draft = ""
      sent.append(comment)
      setCount(commentsCount + 1)
      return true
    } catch {
      errorMessage = error.localizedDescription
      return false
    }
  }

  func delete(_ comment: PostComment) async {
    guard !deletingIds.contains(comment.id) else { return }
    deletingIds.insert(comment.id)
    defer { deletingIds.remove(comment.id) }
    do {
      try await commentService.deleteComment(id: comment.id)
      loaded.removeAll { $0.id == comment.id }
      sent.removeAll { $0.id == comment.id }
      setCount(commentsCount - 1)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Helpers

  /// The comment's author and the post's author may delete it (admins too, on the server).
  func canDelete(_ comment: PostComment) -> Bool {
    guard let currentUserId else { return false }
    return comment.author.id == currentUserId || post.author.id == currentUserId
  }

  func isMine(_ comment: PostComment) -> Bool {
    comment.author.id == currentUserId
  }

  private func setCount(_ count: Int) {
    commentsCount = max(0, count)
    onCountChange?(commentsCount)
  }
}
