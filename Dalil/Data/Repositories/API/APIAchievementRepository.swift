//
//  APIAchievementRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIAchievementRepository: AchievementRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func getAll() async throws -> [Achievement] {
    try await client.send(AchievementEndpoints.all).map { $0.toDomain() }
  }

  func mine() async throws -> [Achievement] {
    try await client.send(UserEndpoints.myAchievements).map { $0.toDomain() }
  }
}
