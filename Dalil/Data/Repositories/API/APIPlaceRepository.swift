//
//  APIPlaceRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIPlaceRepository: PlaceRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func list(category: PlaceCategory?, query: String?, cursor: String?, limit: Int) async throws -> Page<Place> {
    let endpoint = PlaceEndpoints.list(category: category?.rawValue, query: query, cursor: cursor, limit: limit)
    return try await client.send(endpoint).toDomain { $0.toDomain() }
  }

  func trending(limit: Int) async throws -> [Place] {
    try await client.send(PlaceEndpoints.trending(limit: limit)).map { $0.toDomain() }
  }

  func get(id: String) async throws -> Place {
    try await client.send(PlaceEndpoints.place(id: id)).toDomain()
  }
}

// MARK: - AR Experience Repository

final class APIARExperienceRepository: ARExperienceRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func getByPlace(placeId: String) async throws -> ARExperience {
    try await client.send(PlaceEndpoints.arExperience(placeId: placeId)).toDomain()
  }
}
