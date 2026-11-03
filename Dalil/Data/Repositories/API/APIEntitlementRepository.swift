//
//  APIEntitlementRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIEntitlementRepository: EntitlementRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func submitAppleTransaction(signedTransaction: String) async throws -> [Entitlement] {
    try await client.send(StoreEndpoints.submitAppleTransaction(signedTransaction: signedTransaction)).map { $0.toDomain() }
  }

  func list() async throws -> [Entitlement] {
    try await client.send(StoreEndpoints.entitlements).map { $0.toDomain() }
  }
}
