//
//  SupabasePlaceRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §3: `rpc/search_places` (search + keyset), `places` (trending, detail), `ar_experiences`.
final class SupabasePlaceRepository: PlaceRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - PlaceRepositoryProtocol

  func list(category: PlaceCategory?, query: String?, cursor: String?, limit: Int) async throws -> Page<Place> {
    let after = try KeysetCursor.decode(CreatedAtCursor.self, from: cursor)
    let params = SearchPlacesParamsDTO(
      pQ: query?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
      pCategory: category?.rawValue,
      pLimit: KeysetPage.fetchLimit(limit),
      pCursorCreatedAt: after?.createdAt,
      pCursorId: after?.id
    )
    return try await withDataErrors {
      let rows: [PlaceRowDTO] = try await client.rpc("search_places", params: params)
        .select(PlaceRowDTO.columns).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: \.cursor) { try $0.toDomain(media: media) }
    }
  }

  /// `rating × reviewCount` desc (the generated `popularity` column).
  func trending(limit: Int) async throws -> [Place] {
    try await withDataErrors {
      let rows: [PlaceRowDTO] = try await client.from("places").select(PlaceRowDTO.columns)
        .order("popularity", ascending: false).order("id", ascending: false)
        .limit(min(max(limit, 1), 50)).execute().value
      return try rows.map { try $0.toDomain(media: media) }
    }
  }

  func get(id: String) async throws -> Place {
    try await withDataErrors {
      let row: PlaceRowDTO = try await client.from("places").select(PlaceRowDTO.columns)
        .eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }
}

// MARK: - AR Experience Repository

final class SupabaseARExperienceRepository: ARExperienceRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  /// `DataError.notFound` when the place has none (`.single()` on zero rows).
  func getByPlace(placeId: String) async throws -> ARExperience {
    try await withDataErrors {
      let row: ARExperienceRowDTO = try await client.from("ar_experiences").select(ARExperienceRowDTO.columns)
        .eq("place_id", value: placeId).single().execute().value
      return row.toDomain()
    }
  }

  /// `rpc/record_ar_view`: grants `first-ar` once (PT404 when the experience is gone).
  func recordView(experienceId: String) async throws -> Bool {
    try await withDataErrors {
      try await client.rpc("record_ar_view", params: ["p_experience_id": experienceId]).execute().value
    }
  }
}

extension String {
  /// `nil` for an empty string (optional query parameters).
  nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
