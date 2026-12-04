//
//  SupabasePhotoChallengeRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
import Supabase

/// `rpc/complete_photo_challenge`: stores the first success per (user, place) and grants its XP
/// through the achievements catalog. The recognition itself ran on the device.
final class SupabasePhotoChallengeRepository: PhotoChallengeRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - PhotoChallengeRepositoryProtocol

  func complete(placeId: String) async throws -> PhotoChallengeReward {
    try await withDataErrors {
      let dto: PhotoChallengeResultDTO = try await client
        .rpc("complete_photo_challenge", params: PhotoChallengeParamsDTO(pPlaceId: placeId)).execute().value
      return try dto.toDomain()
    }
  }
}
