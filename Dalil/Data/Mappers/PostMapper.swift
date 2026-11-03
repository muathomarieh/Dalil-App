//
//  PostMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PostDTO {
  func toDomain() -> Post {
    Post(
      id: id,
      author: author.toDomain(),
      title: title,
      text: text,
      hashtags: hashtags,
      category: PostCategory(rawValue: category) ?? .personal,
      placeId: placeId,
      placeName: placeName,
      location: location,
      imageURLs: imageURLs,
      likesCount: likesCount,
      likedByMe: likedByMe,
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

nonisolated extension LikeResponseDTO {
  func toDomain() -> PostLikeState {
    PostLikeState(likesCount: likesCount, likedByMe: likedByMe)
  }
}

nonisolated extension CreatePostRequestDTO {
  init(_ draft: PostDraft) {
    self.init(
      title: draft.title,
      text: draft.text,
      hashtags: draft.hashtags,
      category: draft.category.rawValue,
      placeId: draft.placeId,
      location: draft.location,
      imageURLs: draft.imageURLs
    )
  }
}

nonisolated extension UpdatePostRequestDTO {
  init(_ update: PostUpdate) {
    self.init(
      title: update.title,
      text: update.text,
      hashtags: update.hashtags,
      category: update.category?.rawValue,
      location: update.location
    )
  }
}
