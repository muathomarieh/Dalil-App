//
//  SupabaseReviewRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
import Supabase

/// Place reviews: the `place_reviews_feed` view (keyset on `created_at desc, id desc`) and
/// `place_reviews` writes (column grants + RLS: author only). `places.rating` / `review_count` follow
/// by trigger.
final class SupabaseReviewRepository: ReviewRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - ReviewRepositoryProtocol

  func list(placeId: String, cursor: String?, limit: Int) async throws -> Page<Review> {
    let after = try KeysetCursor.decode(CreatedAtCursor.self, from: cursor)
    return try await withDataErrors {
      var request = client.from("place_reviews_feed").select(ReviewRowDTO.columns).eq("place_id", value: placeId)
      if let after {
        let value = "\"\(after.createdAt)\""
        request = request.or("created_at.lt.\(value),and(created_at.eq.\(value),id.lt.\(after.id))")
      }
      let rows: [ReviewRowDTO] = try await request
        .order("created_at", ascending: false).order("id", ascending: false)
        .limit(KeysetPage.fetchLimit(limit)).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: \.cursor) { try $0.toDomain(media: media) }
    }
  }

  func mine(placeId: String) async throws -> Review? {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let rows: [ReviewRowDTO] = try await client.from("place_reviews_feed").select(ReviewRowDTO.columns)
        .eq("place_id", value: placeId).eq("author_id", value: userId).limit(1).execute().value
      return try rows.first?.toDomain(media: media)
    }
  }

  /// A second review of the same place fails with `DataError.conflict` (unique per user and place).
  func create(placeId: String, _ draft: ReviewDraft) async throws -> Review {
    let created: IdRowDTO = try await withDataErrors {
      try await client.from("place_reviews").insert(ReviewInsertRowDTO(placeId: placeId, draft: draft))
        .select("id").single().execute().value
    }
    return try await get(id: created.id)
  }

  /// Not the author → RLS matches no row → `DataError.notFound`.
  func update(id: String, _ draft: ReviewDraft) async throws -> Review {
    _ = try await withDataErrors {
      try await client.from("place_reviews").update(ReviewUpdateRowDTO(draft)).eq("id", value: id)
        .select("id").single().execute().value as IdRowDTO
    }
    return try await get(id: id)
  }

  func delete(id: String) async throws {
    try await withDataErrors {
      try await client.from("place_reviews").delete(returning: .minimal).eq("id", value: id).execute()
    }
  }

  // MARK: - Helpers
  private func get(id: String) async throws -> Review {
    try await withDataErrors {
      let row: ReviewRowDTO = try await client.from("place_reviews_feed").select(ReviewRowDTO.columns)
        .eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }
}
