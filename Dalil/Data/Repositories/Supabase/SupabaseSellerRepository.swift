//
//  SupabaseSellerRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §7.3. Storefront and listings are plain table writes guarded by RLS (`role = business`,
/// own storefront only) and the `validate_product` trigger; orders and stats are RPCs.
final class SupabaseSellerRepository: SellerRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - Storefront

  /// `DataError.notFound` until the storefront exists.
  func myProfile() async throws -> SellerProfile {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let row: SellerProfileRowDTO = try await client.from("seller_profiles").select(SellerProfileRowDTO.columns)
        .eq("user_id", value: userId).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  /// Create or update (`on_conflict=user_id`; `user_id` defaults to `auth.uid()`). Non-business → 403.
  func upsertProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile {
    try await withDataErrors {
      let row: SellerProfileRowDTO = try await client.from("seller_profiles")
        .upsert(SellerProfileUpsertRowDTO(draft, media: media), onConflict: "user_id")
        .select(SellerProfileRowDTO.columns).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  // MARK: - Listings

  /// Every listing of the caller's storefront, active or not, newest first.
  func myProducts(cursor: String?, limit: Int) async throws -> Page<Product> {
    let after = try KeysetCursor.decode(CreatedAtCursor.self, from: cursor)
    return try await withDataErrors {
      let userId = try await client.currentUserId()
      var request = client.from("products").select(ProductRowDTO.ownedColumns).eq("seller.user_id", value: userId)
      if let after {
        let value = "\"\(after.createdAt)\""
        request = request.or("created_at.lt.\(value),and(created_at.eq.\(value),id.lt.\(after.id))")
      }
      let rows: [ProductRowDTO] = try await request
        .order("created_at", ascending: false).order("id", ascending: false)
        .limit(KeysetPage.fetchLimit(limit)).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: { CreatedAtCursor(createdAt: $0.createdAt, id: $0.id) }) {
        try $0.toDomain(media: media)
      }
    }
  }

  func createProduct(_ draft: ProductDraft) async throws -> Product {
    let seller = try await myProfile()
    let created: IdRowDTO = try await withDataErrors {
      try await client.from("products").insert(ProductInsertRowDTO(draft, sellerId: seller.id, media: media))
        .select("id").single().execute().value
    }
    return try await product(id: created.id)
  }

  /// Not the owner → RLS matches no row → `DataError.notFound`.
  func updateProduct(id: String, _ update: ProductUpdate) async throws -> Product {
    _ = try await withDataErrors {
      try await client.from("products").update(ProductUpdateRowDTO(update, media: media))
        .eq("id", value: id).select("id").single().execute().value as IdRowDTO
    }
    return try await product(id: id)
  }

  /// Soft delete: `is_active = false` (order lines keep pointing at the product).
  func deleteProduct(id: String) async throws {
    _ = try await withDataErrors {
      try await client.from("products").update(["is_active": false])
        .eq("id", value: id).select("id").single().execute().value as IdRowDTO
    }
  }

  // MARK: - Orders & Stats

  /// `rpc/seller_orders` owns its keyset: its `nextCursor` is passed back unchanged.
  func orders(status: OrderStatus?, cursor: String?, limit: Int) async throws -> Page<SellerOrder> {
    try await withDataErrors {
      let params = SellerOrdersParamsDTO(pStatus: status?.rawValue, pLimit: min(max(limit, 1), 50), pCursor: cursor)
      let page: PageDTO<SellerOrderDTO> = try await client.rpc("seller_orders", params: params).execute().value
      return page.toDomain { $0.toDomain(media: media) }
    }
  }

  func updateOrder(orderId: String, _ update: SellerOrderUpdate) async throws -> SellerOrder {
    try await withDataErrors {
      let params = SellerUpdateOrderParamsDTO(pOrderId: orderId, pStatus: update.status.rawValue, pTrackingNumber: update.trackingNumber)
      let dto: SellerOrderDTO = try await client.rpc("seller_update_order", params: params).execute().value
      return dto.toDomain(media: media)
    }
  }

  func stats() async throws -> SellerStats {
    try await withDataErrors {
      let dto: SellerStatsDTO = try await client.rpc("seller_stats").execute().value
      return dto.toDomain()
    }
  }

  // MARK: - Helpers

  private func product(id: String) async throws -> Product {
    try await withDataErrors {
      let row: ProductRowDTO = try await client.from("products").select(ProductRowDTO.columns)
        .eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }
}
