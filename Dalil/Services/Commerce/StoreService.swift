//
//  StoreService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Browsing the marketplace: curated home, search / filter / sort with pagination, details.
final class StoreService: StoreServiceProtocol {

  // MARK: - Dependencies
  private let repository: StoreRepositoryProtocol

  // MARK: - Init
  init(repository: StoreRepositoryProtocol) {
    self.repository = repository
  }

  // MARK: - Browse
  func config() async throws -> StoreConfig {
    try await repository.config()
  }

  func home() async throws -> StoreHome {
    try await repository.home()
  }

  func browse(_ query: ProductQuery, cursor: String?) async throws -> Page<Product> {
    var query = query
    let text = query.text?.trimmingCharacters(in: .whitespacesAndNewlines)
    query.text = text?.isEmpty == true ? nil : text
    return try await repository.products(query, cursor: cursor, limit: Page<Product>.defaultLimit)
  }

  func product(id: String) async throws -> Product {
    try await repository.product(id: id)
  }

  func seller(id: String) async throws -> SellerProfile {
    try await repository.seller(id: id)
  }
}
