//
//  ReviewDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// A row of the `public.place_reviews_feed` view (a review with its author).
nonisolated struct ReviewRowDTO: Codable, Sendable {
  static let columns = "id,place_id,author_id,author_display_name,author_avatar_path,author_level,rating,text,created_at,updated_at"

  let id: String
  let placeId: String
  let authorId: String
  let authorDisplayName: String
  /// Path in bucket `avatars`.
  let authorAvatarPath: String?
  let authorLevel: Int
  let rating: Int
  let text: String
  let createdAt: String
  let updatedAt: String

  enum CodingKeys: String, CodingKey {
    case id, rating, text
    case placeId = "place_id"
    case authorId = "author_id"
    case authorDisplayName = "author_display_name"
    case authorAvatarPath = "author_avatar_path"
    case authorLevel = "author_level"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

/// `INSERT place_reviews`: exactly the columns clients may write. `user_id` defaults to `auth.uid()`.
nonisolated struct ReviewInsertRowDTO: Encodable, Sendable {
  let placeId: String
  let rating: Int
  let text: String

  enum CodingKeys: String, CodingKey {
    case rating, text
    case placeId = "place_id"
  }
}

/// `PATCH place_reviews` (rating and text are the only updatable columns).
nonisolated struct ReviewUpdateRowDTO: Encodable, Sendable {
  let rating: Int
  let text: String
}
