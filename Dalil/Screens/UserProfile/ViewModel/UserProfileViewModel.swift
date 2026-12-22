//
//  UserProfileViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

/// Another traveler's profile: who they are, their level and achievements, and their posts.
@MainActor
@Observable
final class UserProfileViewModel {

  // MARK: - Properties
  let userId: String
  private(set) var profile: PublicProfile?
  private(set) var achievements: [Achievement] = []
  private(set) var totalAchievements = 0
  private(set) var posts: [Post] = []
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  /// Set when the profile itself can't be loaded; the screen shows a retry state.
  private(set) var loadError: String?
  /// Non-blocking failures (next page, like) shown as an alert.
  var errorMessage: String?

  // MARK: - Dependencies
  private let userService: UserServiceProtocol
  private let achievementService: AchievementServiceProtocol
  private let postService: PostServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?
  private var pendingLikes: Set<String> = []

  // MARK: - Init
  init(userId: String, userService: UserServiceProtocol, achievementService: AchievementServiceProtocol,
       postService: PostServiceProtocol) {
    self.userId = userId
    self.userService = userService
    self.achievementService = achievementService
    self.postService = postService
  }

  // MARK: - Load
  func load() async {
    isLoading = true
    loadError = nil
    defer { isLoading = false }
    do {
      async let profile = userService.getProfile(id: userId)
      async let earned = achievementService.getAchievements(of: userId)
      async let all = achievementService.getAllAchievements()
      async let page = postService.getPosts(PostFilter(authorId: userId), cursor: nil)
      self.profile = try await profile
      // The rest of the page still shows if achievements or posts fail.
      achievements = (try? await earned) ?? []
      totalAchievements = (try? await all.count) ?? 0
      if let first = try? await page {
        posts = first.items
        nextCursor = first.nextCursor
      }
    } catch is CancellationError {
    } catch {
      loadError = error.localizedDescription
    }
  }

  /// Loads the next page of posts when `post` is the last one loaded.
  func loadMoreIfNeeded(after post: Post) async {
    guard post.id == posts.last?.id, let cursor = nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let page = try await postService.getPosts(PostFilter(authorId: userId), cursor: cursor)
      let known = Set(posts.map(\.id))
      posts += page.items.filter { !known.contains($0.id) }
      nextCursor = page.nextCursor
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Actions

  /// Optimistically flips the like, then applies the server's count; rolls back on failure.
  func toggleLike(_ post: Post) async {
    guard let index = posts.firstIndex(where: { $0.id == post.id }), !pendingLikes.contains(post.id) else { return }
    let original = posts[index]
    let liked = !original.likedByMe
    posts[index].likedByMe = liked
    posts[index].likesCount = max(0, original.likesCount + (liked ? 1 : -1))
    pendingLikes.insert(post.id)
    defer { pendingLikes.remove(post.id) }
    do {
      let state = try await postService.setLiked(liked, postId: post.id)
      update(post.id) { $0.likedByMe = state.likedByMe; $0.likesCount = state.likesCount }
    } catch {
      update(post.id) { $0.likedByMe = original.likedByMe; $0.likesCount = original.likesCount }
      errorMessage = error.localizedDescription
    }
  }

  func setCommentsCount(_ count: Int, postId: String) {
    update(postId) { $0.commentsCount = count }
  }

  // MARK: - Helpers
  private func update(_ id: String, _ change: (inout Post) -> Void) {
    guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
    change(&posts[index])
  }
}
