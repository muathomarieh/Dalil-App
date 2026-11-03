//
//  PostDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated struct PostDTO: Codable, Sendable {
  let id: String
  let author: UserSummaryDTO
  let title: String?
  let text: String
  let hashtags: [String]
  let category: String
  let placeId: String?
  let placeName: String?
  let location: String?
  let imageURLs: [String]
  let likesCount: Int
  let likedByMe: Bool
  let createdAt: Date
  let updatedAt: Date
}

/// Body of `POST /posts`.
nonisolated struct CreatePostRequestDTO: Encodable, Sendable {
  let title: String?
  let text: String
  let hashtags: [String]
  let category: String
  let placeId: String?
  let location: String?
  let imageURLs: [String]
}

/// Body of `PATCH /posts/:id`; `nil` fields are omitted.
nonisolated struct UpdatePostRequestDTO: Encodable, Sendable {
  let title: String?
  let text: String?
  let hashtags: [String]?
  let category: String?
  let location: String?
}

/// Response of `PUT` / `DELETE /posts/:id/like`.
nonisolated struct LikeResponseDTO: Codable, Sendable {
  let likesCount: Int
  let likedByMe: Bool
}
