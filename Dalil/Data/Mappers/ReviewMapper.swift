//
//  ReviewMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

nonisolated extension ReviewRowDTO {
  func toDomain(media: StorageMedia) throws -> Review {
    Review(
      id: id,
      placeId: placeId,
      author: UserSummary(
        id: authorId,
        displayName: authorDisplayName,
        avatarURL: media.displayURL(for: authorAvatarPath, in: .avatars),
        level: authorLevel
      ),
      rating: rating,
      text: text,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt)
    )
  }

  var cursor: CreatedAtCursor { CreatedAtCursor(createdAt: createdAt, id: id) }
}

nonisolated extension ReviewInsertRowDTO {
  init(placeId: String, draft: ReviewDraft) {
    self.init(placeId: placeId, rating: draft.rating, text: draft.text)
  }
}

nonisolated extension ReviewUpdateRowDTO {
  init(_ draft: ReviewDraft) {
    self.init(rating: draft.rating, text: draft.text)
  }
}
