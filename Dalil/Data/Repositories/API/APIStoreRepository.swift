//
//  APIStoreRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIStoreRepository: StoreRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func config() async throws -> StoreConfig {
    try await client.send(StoreEndpoints.config).toDomain()
  }

  func home() async throws -> StoreHome {
    try await client.send(StoreEndpoints.home).toDomain()
  }

  func products(_ query: ProductQuery, cursor: String?, limit: Int) async throws -> Page<Product> {
    try await client.send(StoreEndpoints.products(query, cursor: cursor, limit: limit)).toDomain { $0.toDomain() }
  }

  func product(id: String) async throws -> Product {
    try await client.send(StoreEndpoints.product(id: id)).toDomain()
  }

  func seller(id: String) async throws -> SellerProfile {
    try await client.send(StoreEndpoints.seller(id: id)).toDomain()
  }
}
