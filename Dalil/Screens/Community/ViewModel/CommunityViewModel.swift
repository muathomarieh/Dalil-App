//
//  CommunityViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

@MainActor
@Observable
final class CommunityViewModel {

  // MARK: - Properties
  private(set) var posts: [Post] = []
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  /// Set when the first page fails; the screen shows a retry state.
  private(set) var loadError: String?
  /// Non-blocking failures (next page, like) shown as an alert.
  var errorMessage: String?

  var selectedCategory: CommunityCategories = .Trending
  var searchText = ""

  /// `true` once a page with no `nextCursor` has been loaded.
  var hasMore: Bool { nextCursor != nil }

  /// The search the loaded `posts` belong to (trimmed `searchText` when they were requested).
  private(set) var activeQuery = ""

  // MARK: - Dependencies
  private let postService: PostServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?
  /// Posts with a like request in flight; further taps are ignored until it settles.
  private var pendingLikes: Set<String> = []

  // MARK: - Init
  init(postService: PostServiceProtocol) {
    self.postService = postService
  }

  // MARK: - Load

  /// Reloads the first page for the selected category. Keeps current posts visible while loading.
  func refresh() async {
    isLoading = true
    loadError = nil
    do {
      let filter = filter
      let page = try await postService.getPosts(filter, cursor: nil)
      posts = page.items
      nextCursor = page.nextCursor
      activeQuery = filter.query ?? ""
    } catch is CancellationError {
      // The view went away; keep what we have.
    } catch {
      if posts.isEmpty {
        loadError = error.localizedDescription
      } else {
        errorMessage = error.localizedDescription
      }
    }
    isLoading = false
  }

  /// Debounced server-side search: call whenever `searchText` changes (the view's `.task(id:)`
  /// cancels the previous call, so only the last keystroke reaches the server).
  func searchTextChanged() async {
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard query != activeQuery else { return }
    do {
      try await Task.sleep(for: Self.searchDebounce)
    } catch {
      return
    }
    nextCursor = nil
    await refresh()
  }

  func selectCategory(_ category: CommunityCategories) async {
    guard category != selectedCategory else { return }
    selectedCategory = category
    posts = []
    nextCursor = nil
    await refresh()
  }

  /// Loads the next page when `post` is the last loaded one.
  func loadMoreIfNeeded(after post: Post) async {
    guard post.id == posts.last?.id else { return }
    await loadMore()
  }

  func loadMore() async {
    guard let cursor = nextCursor, !isLoadingMore, !isLoading else { return }
    isLoadingMore = true
    do {
      let page = try await postService.getPosts(filter, cursor: cursor)
      let known = Set(posts.map(\.id))
      posts.append(contentsOf: page.items.filter { !known.contains($0.id) })
      nextCursor = page.nextCursor
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoadingMore = false
  }

  // MARK: - Actions

  /// Optimistically flips the like, then applies the server's count; rolls back on failure.
  func toggleLike(_ post: Post) async {
    guard let index = posts.firstIndex(where: { $0.id == post.id }),
          !pendingLikes.contains(post.id) else { return }

    let original = posts[index]
    let liked = !original.likedByMe
    posts[index].likedByMe = liked
    posts[index].likesCount = max(0, original.likesCount + (liked ? 1 : -1))
    pendingLikes.insert(post.id)
    defer { pendingLikes.remove(post.id) }

    do {
      let state = try await postService.setLiked(liked, postId: post.id)
      update(post.id) {
        $0.likedByMe = state.likedByMe
        $0.likesCount = state.likesCount
      }
    } catch {
      update(post.id) {
        $0.likedByMe = original.likedByMe
        $0.likesCount = original.likesCount
      }
      errorMessage = (error as? DataError) == .unauthorized
        ? "Sign in to like posts."
        : error.localizedDescription
    }
  }

  // MARK: - Helpers

  /// `Trending` is the whole feed ranked by recent likes (`sort=trending`); the other chips filter
  /// by category, newest first. The search text is sent to the server as `q`.
  private var filter: PostFilter {
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    var filter = selectedCategory == .Trending
      ? PostFilter(sort: .trending)
      : PostFilter(category: selectedCategory.postCategory)
    filter.query = query.isEmpty ? nil : query
    return filter
  }

  private static let searchDebounce: Duration = .milliseconds(300)

  /// Applies `change` to the post with `id` if it is still loaded (the list may have been refreshed meanwhile).
  private func update(_ id: String, _ change: (inout Post) -> Void) {
    guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
    change(&posts[index])
  }
}
