//
//  SupabaseCartRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §7.4 cart over `cart_items` (RLS: own rows). The `validate_cart_item` trigger rejects
/// digital, inactive, over-stock and mixed-currency lines (422).
final class SupabaseCartRepository: CartRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - CartRepositoryProtocol

  func cart() async throws -> Cart {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let rows: [CartItemRowDTO] = try await client.from("cart_items").select(CartItemRowDTO.columns)
        .eq("user_id", value: userId).order("created_at").order("product_id").execute().value
      return try rows.toCart(media: media)
    }
  }

  func setQuantity(_ quantity: Int, productId: String) async throws -> Cart {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      if quantity <= 0 {
        try await client.from("cart_items").delete(returning: .minimal)
          .eq("user_id", value: userId).eq("product_id", value: productId).execute()
      } else {
        try await client.from("cart_items")
          .upsert(CartItemUpsertRowDTO(productId: productId, quantity: quantity), onConflict: "user_id,product_id", returning: .minimal)
          .execute()
      }
    }
    return try await cart()
  }

  func clear() async throws {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      try await client.from("cart_items").delete(returning: .minimal).eq("user_id", value: userId).execute()
    }
  }
}
