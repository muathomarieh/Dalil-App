//
//  Post.swift
//  Dalil
//
//  Created by Muath Omarieh on 12/02/2026.
//

import Foundation

/// A community post (`Post` in docs/API.md §4). The author is a `UserSummary`, never a full profile copy.
nonisolated struct Post: Identifiable, Hashable, Sendable {
  let id: String
  let author: UserSummary
  var title: String?
  var text: String
  var hashtags: [String]
  var category: PostCategory
  let placeId: String?
  let placeName: String?
  var location: String?
  var imageURLs: [String]
  var likesCount: Int
  var likedByMe: Bool
  let createdAt: Date
  var updatedAt: Date
  /// Counted by the server (`posts.comments_count`).
  var commentsCount: Int = 0
}

nonisolated enum PostCategory: String, CaseIterable, Hashable, Sendable {
  case trending
  case historical
  case food
  case culture
  case adventure
  case personal

  var title: String {
    switch self {
    case .trending: String(localized: "Trending")
    case .historical: String(localized: "Historical")
    case .food: String(localized: "Food", comment: "Community category")
    case .culture: String(localized: "Culture")
    case .adventure: String(localized: "Adventure")
    case .personal: String(localized: "Personal")
    }
  }
}

/// Everything needed to publish a new post. Images are uploaded first; `imageURLs` holds their public URLs.
nonisolated struct PostDraft: Hashable, Sendable {
  var title: String?
  var text: String
  var hashtags: [String]
  var category: PostCategory
  var placeId: String?
  var location: String?
  var imageURLs: [String] = []

  static let maxTextLength = 500
  static let maxImages = 4
}

/// Author-editable fields of a post (`PATCH /posts/:id`). `nil` leaves a field unchanged.
nonisolated struct PostUpdate: Hashable, Sendable {
  var title: String?
  var text: String?
  var hashtags: [String]?
  var category: PostCategory?
  var location: String?
}

/// Which posts to list (`GET /posts` filters). All `nil` → the whole feed, newest first.
nonisolated struct PostFilter: Hashable, Sendable {
  var category: PostCategory?
  var placeId: String?
  var authorId: String?
  /// Server-side full-text search over title, hashtags and text (prefix match; `#` ignored).
  var query: String?
  var sort: PostSort = .newest

  static let feed = PostFilter()
}

/// `sort=` of `GET /posts`.
nonisolated enum PostSort: String, CaseIterable, Hashable, Sendable {
  /// Newest first (default).
  case newest
  /// Most likes in the last 7 days, then newest.
  case trending
}

/// Result of liking / unliking a post, as counted by the server.
nonisolated struct PostLikeState: Hashable, Sendable {
  let likesCount: Int
  let likedByMe: Bool
}
