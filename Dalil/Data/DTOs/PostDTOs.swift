//
//  PostDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// A row of the `public.posts_feed` view, also returned by `rpc/list_posts` (which adds the trending
/// keyset columns `trending_score` / `window_end`).
nonisolated struct PostRowDTO: Codable, Sendable {
  let id: String
  let authorId: String
  let authorDisplayName: String
  let authorAvatarPath: String?
  let authorLevel: Int
  let title: String?
  let text: String
  let hashtags: [String]
  let category: String
  let placeId: String?
  let placeName: String?
  let location: String?
  /// Paths in bucket `post-images` (`<author id>/<file>`).
  let imagePaths: [String]
  let likesCount: Int
  let likedByMe: Bool
  /// Added in 20261221000100; optional so an older backend still decodes (as 0 comments).
  let commentsCount: Int?
  let createdAt: String
  let updatedAt: String
  let trendingScore: Int?
  let windowEnd: String?

  enum CodingKeys: String, CodingKey {
    case id, title, text, hashtags, category, location
    case authorId = "author_id"
    case authorDisplayName = "author_display_name"
    case authorAvatarPath = "author_avatar_path"
    case authorLevel = "author_level"
    case placeId = "place_id"
    case placeName = "place_name"
    case imagePaths = "image_paths"
    case likesCount = "likes_count"
    case likedByMe = "liked_by_me"
    case commentsCount = "comments_count"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case trendingScore = "trending_score"
    case windowEnd = "window_end"
  }
}

/// Body of `rpc/list_posts`.
nonisolated struct ListPostsParamsDTO: Encodable, Sendable {
  let pCategory: String?
  let pPlaceId: String?
  let pAuthorId: String?
  let pQ: String?
  let pSort: String
  let pLimit: Int
  let pCursorCreatedAt: String?
  let pCursorId: String?
  let pCursorScore: Int?
  let pWindowEnd: String?

  enum CodingKeys: String, CodingKey {
    case pCategory = "p_category"
    case pPlaceId = "p_place_id"
    case pAuthorId = "p_author_id"
    case pQ = "p_q"
    case pSort = "p_sort"
    case pLimit = "p_limit"
    case pCursorCreatedAt = "p_cursor_created_at"
    case pCursorId = "p_cursor_id"
    case pCursorScore = "p_cursor_score"
    case pWindowEnd = "p_window_end"
  }
}

/// `INSERT posts`: exactly the columns clients may write. `author_id` defaults to `auth.uid()`.
nonisolated struct PostInsertRowDTO: Encodable, Sendable {
  let title: String?
  let text: String
  let hashtags: [String]
  let category: String
  let placeId: String?
  let location: String?
  let imagePaths: [String]

  enum CodingKeys: String, CodingKey {
    case title, text, hashtags, category, location
    case placeId = "place_id"
    case imagePaths = "image_paths"
  }
}

/// `PATCH posts`; `nil` fields are omitted (unchanged).
nonisolated struct PostUpdateRowDTO: Encodable, Sendable {
  let title: String?
  let text: String?
  let hashtags: [String]?
  let category: String?
  let location: String?
}

/// Body of `rpc/like_post` / `rpc/unlike_post`.
nonisolated struct PostIdParamsDTO: Encodable, Sendable {
  let pPostId: String

  enum CodingKeys: String, CodingKey {
    case pPostId = "p_post_id"
  }
}

/// Result row of `rpc/like_post` / `rpc/unlike_post`.
nonisolated struct LikeStateRowDTO: Codable, Sendable {
  let likesCount: Int
  let likedByMe: Bool

  enum CodingKeys: String, CodingKey {
    case likesCount = "likes_count"
    case likedByMe = "liked_by_me"
  }
}

/// `select=id` after an insert / update.
nonisolated struct IdRowDTO: Codable, Sendable {
  let id: String
}
