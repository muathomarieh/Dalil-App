//
//  PostComment.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

/// A comment on a community post. Comments are listed oldest first and are never edited; the
/// comment's author, the post's author or an admin may delete one. The post's `commentsCount` is
/// counted on the server.
nonisolated struct PostComment: Identifiable, Hashable, Sendable {
  let id: String
  let postId: String
  let author: UserSummary
  let text: String
  let createdAt: Date

  /// Mirrors the server check (`post_comments`): 1–500 characters after trimming.
  static let maxTextLength = 500
}
