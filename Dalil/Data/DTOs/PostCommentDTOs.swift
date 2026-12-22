//
//  PostCommentDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

/// A row of the `public.post_comments_feed` view (a comment with its author).
nonisolated struct PostCommentRowDTO: Codable, Sendable {
  static let columns = "id,post_id,author_id,author_display_name,author_avatar_path,author_level,text,created_at"

  let id: String
  let postId: String
  let authorId: String
  let authorDisplayName: String
  /// Path in bucket `avatars`.
  let authorAvatarPath: String?
  let authorLevel: Int
  let text: String
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id, text
    case postId = "post_id"
    case authorId = "author_id"
    case authorDisplayName = "author_display_name"
    case authorAvatarPath = "author_avatar_path"
    case authorLevel = "author_level"
    case createdAt = "created_at"
  }
}

/// `INSERT post_comments`: exactly the columns clients may write. `author_id` defaults to `auth.uid()`.
nonisolated struct PostCommentInsertRowDTO: Encodable, Sendable {
  let postId: String
  let text: String

  enum CodingKeys: String, CodingKey {
    case text
    case postId = "post_id"
  }
}
