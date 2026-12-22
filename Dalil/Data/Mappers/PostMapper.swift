//
//  PostMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PostRowDTO {
  func toDomain(media: StorageMedia) throws -> Post {
    Post(
      id: id,
      author: UserSummary(
        id: authorId,
        displayName: authorDisplayName,
        avatarURL: media.displayURL(for: authorAvatarPath, in: .avatars),
        level: authorLevel
      ),
      title: title,
      text: text,
      hashtags: hashtags,
      category: PostCategory(rawValue: category) ?? .personal,
      placeId: placeId,
      placeName: placeName,
      location: location,
      imageURLs: media.displayURLs(for: imagePaths, in: .postImages),
      likesCount: likesCount,
      likedByMe: likedByMe,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt),
      commentsCount: commentsCount ?? 0
    )
  }

  /// Keyset of this row for `sort` (trending rows also carry their score and the frozen window).
  func cursor(sort: PostSort) -> PostsCursor {
    PostsCursor(
      sort: sort.rawValue,
      createdAt: PostgresTimestamp.normalized(createdAt),
      id: id,
      score: sort == .trending ? trendingScore : nil,
      windowEnd: sort == .trending ? windowEnd.map(PostgresTimestamp.normalized) : nil
    )
  }
}

nonisolated extension LikeStateRowDTO {
  func toDomain() -> PostLikeState {
    PostLikeState(likesCount: likesCount, likedByMe: likedByMe)
  }
}

nonisolated extension PostInsertRowDTO {
  /// `imageURLs` are the public URLs from the upload step; the row stores their `post-images` paths.
  init(_ draft: PostDraft, media: StorageMedia) {
    self.init(
      title: draft.title,
      text: draft.text,
      hashtags: draft.hashtags,
      category: draft.category.rawValue,
      placeId: draft.placeId,
      location: draft.location,
      imagePaths: media.storedValues(for: draft.imageURLs, in: .postImages)
    )
  }
}

nonisolated extension PostUpdateRowDTO {
  init(_ update: PostUpdate) {
    self.init(
      title: update.title,
      text: update.text,
      hashtags: update.hashtags,
      category: update.category?.rawValue,
      location: update.location
    )
  }

  var isEmpty: Bool { title == nil && text == nil && hashtags == nil && category == nil && location == nil }
}
