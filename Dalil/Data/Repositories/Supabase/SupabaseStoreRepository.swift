//
//  SupabaseStoreRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §7.2 browse: `rpc/store_config`, `products` / `seller_profiles` (public read, computed
/// fields `is_owned` / `product_count`), with keyset pagination per sort.
final class SupabaseStoreRepository: StoreRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Private Properties
  private static let homeSectionSize = 10

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - StoreRepositoryProtocol

  func config() async throws -> StoreConfig {
    try await withDataErrors {
      let dto: StoreConfigDTO = try await client.rpc("store_config").execute().value
      return dto.toDomain()
    }
  }

  /// The five home sections, fetched in parallel (API.md §7.2 defines each ordering).
  func home() async throws -> StoreHome {
    try await withDataErrors {
      let size = Self.homeSectionSize
      async let featured: [ProductRowDTO] = activeProducts().neq("kind", value: "digital")
        .order("popularity", ascending: false).order("id", ascending: false).limit(size).execute().value
      async let digital: [ProductRowDTO] = activeProducts().eq("kind", value: "digital")
        .order("price_minor").order("id").limit(size).execute().value
      async let experiences: [ProductRowDTO] = activeProducts().eq("kind", value: "experience")
        .order("created_at", ascending: false).order("id", ascending: false).limit(size).execute().value
      async let souvenirs: [ProductRowDTO] = activeProducts().eq("kind", value: "physical")
        .in("category", values: ["souvenirs", "crafts"])
        .order("created_at", ascending: false).order("id", ascending: false).limit(size).execute().value
      async let sellers: [SellerProfileRowDTO] = client.from("seller_profiles").select(SellerProfileRowDTO.columns)
        .order("popularity", ascending: false).order("id", ascending: false).limit(size).execute().value

      return StoreHome(
        featured: try await featured.map { try $0.toDomain(media: media) },
        digital: try await digital.map { try $0.toDomain(media: media) },
        experiences: try await experiences.map { try $0.toDomain(media: media) },
        souvenirs: try await souvenirs.map { try $0.toDomain(media: media) },
        topSellers: try await sellers.map { try $0.toDomain(media: media) }
      )
    }
  }

  func products(_ query: ProductQuery, cursor: String?, limit: Int) async throws -> Page<Product> {
    let after = try KeysetCursor.decode(ProductsCursor.self, from: cursor)
    if let after, after.sort != query.sort.rawValue {
      throw DataError.validation(reason: "This list is out of date. Pull to refresh.")
    }
    return try await withDataErrors {
      var request = activeProducts()
      if let kind = query.kind { request = request.eq("kind", value: kind.rawValue) }
      if let category = query.category { request = request.eq("category", value: category.rawValue) }
      if let sellerId = query.sellerId { request = request.eq("seller_id", value: sellerId) }
      if let city = query.city?.trimmingCharacters(in: .whitespaces).nilIfEmpty {
        request = request.ilike("city", pattern: ProductSearch.escapeLike(city))
      }
      if let tsquery = ProductSearch.prefixQuery(query.text) {
        request = request.textSearch("search_vector", query: tsquery, config: "simple")
      }
      if let after {
        request = request.or(ProductSearch.keysetFilter(sort: query.sort, after: after))
      }
      let rows: [ProductRowDTO] = try await ProductSearch.ordered(request, by: query.sort)
        .limit(KeysetPage.fetchLimit(limit)).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: { $0.cursor(sort: query.sort) }) { try $0.toDomain(media: media) }
    }
  }

  /// Inactive listings stay readable by id (order history, seller hub).
  func product(id: String) async throws -> Product {
    try await withDataErrors {
      let row: ProductRowDTO = try await client.from("products").select(ProductRowDTO.columns)
        .eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  func seller(id: String) async throws -> SellerProfile {
    try await withDataErrors {
      let row: SellerProfileRowDTO = try await client.from("seller_profiles").select(SellerProfileRowDTO.columns)
        .eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  // MARK: - Helpers

  private func activeProducts() -> PostgrestFilterBuilder {
    client.from("products").select(ProductRowDTO.columns).eq("is_active", value: true)
  }
}

/// PostgREST pieces shared by the store browse and the seller hub.
nonisolated enum ProductSearch {

  /// `pet ros` → `pet:* & ros:*` (prefix match, every term required, punctuation ignored), for
  /// `products.search_vector` (`simple` config). `nil` when nothing searchable is left.
  static func prefixQuery(_ text: String?) -> String? {
    guard let text else { return nil }
    let terms = text.lowercased()
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
    return terms.isEmpty ? nil : terms.map { "\($0):*" }.joined(separator: " & ")
  }

  /// Case-insensitive equality through `ilike` without wildcards.
  static func escapeLike(_ value: String) -> String {
    value.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "%", with: "\\%")
      .replacingOccurrences(of: "_", with: "\\_")
  }

  /// Rows strictly after `after` in `sort` order: `or=(key.op.v,and(key.eq.v,id.op.id))`.
  /// Values are double-quoted because timestamps and decimals contain `:` / `.`.
  static func keysetFilter(sort: ProductSort, after: ProductsCursor) -> String {
    let (column, op) = keyset(for: sort)
    let value = "\"\(after.value)\""
    return "\(column).\(op).\(value),and(\(column).eq.\(value),id.\(op).\(after.id))"
  }

  static func ordered(_ request: PostgrestFilterBuilder, by sort: ProductSort) -> PostgrestTransformBuilder {
    let (column, op) = keyset(for: sort)
    let ascending = op == "gt"
    return request.order(column, ascending: ascending).order("id", ascending: ascending)
  }

  private static func keyset(for sort: ProductSort) -> (column: String, op: String) {
    switch sort {
    case .newest: return ("created_at", "lt")
    case .priceAsc: return ("price_minor", "gt")
    case .priceDesc: return ("price_minor", "lt")
    case .rating: return ("popularity", "lt")
    }
  }
}
