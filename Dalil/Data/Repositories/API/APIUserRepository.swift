//
//  APIUserRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIUserRepository: UserRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func me() async throws -> UserModel {
    try await client.send(UserEndpoints.me).toDomain()
  }

  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel {
    try await client.send(UserEndpoints.updateMe(UpdateMeRequestDTO(update))).toDomain()
  }

  func deleteMe() async throws {
    _ = try await client.send(UserEndpoints.deleteMe)
  }

  func summary(id: String) async throws -> UserSummary {
    try await client.send(UserEndpoints.user(id: id)).toDomain()
  }
}
