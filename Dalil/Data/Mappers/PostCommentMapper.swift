//
//  PostCommentMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

nonisolated extension PostCommentRowDTO {
  func toDomain(media: StorageMedia) throws -> PostComment {
    PostComment(
      id: id,
      postId: postId,
      author: UserSummary(
        id: authorId,
        displayName: authorDisplayName,
        avatarURL: media.displayURL(for: authorAvatarPath, in: .avatars),
        level: authorLevel
      ),
      text: text,
      createdAt: try PostgresTimestamp.require(createdAt)
    )
  }

  var cursor: CreatedAtCursor { CreatedAtCursor(createdAt: createdAt, id: id) }
}
