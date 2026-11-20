//
//  SupabaseOrderRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §7.4 orders: checkout and payment confirmation through the `checkout` Edge Function,
/// the order list over `orders` (RLS: buyer), one order through `rpc/my_order`.
final class SupabaseOrderRepository: OrderRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - OrderRepositoryProtocol

  /// `POST /functions/v1/checkout` → 201 `{ order, payment }`. Same key → same order.
  func create(shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult {
    try await withDataErrors {
      let body = CreateOrderRequestDTO(shippingAddress: shippingAddress.map(AddressDTO.init), idempotencyKey: idempotencyKey)
      let dto: CheckoutResponseDTO = try await client.functions.invoke("checkout", options: FunctionInvokeOptions(body: body))
      return dto.toDomain(media: media)
    }
  }

  func list(cursor: String?, limit: Int) async throws -> Page<Order> {
    let after = try KeysetCursor.decode(CreatedAtCursor.self, from: cursor)
    return try await withDataErrors {
      let userId = try await client.currentUserId()
      var request = client.from("orders").select(OrderRowDTO.columns).eq("buyer_id", value: userId)
      if let after {
        let value = "\"\(after.createdAt)\""
        request = request.or("created_at.lt.\(value),and(created_at.eq.\(value),id.lt.\(after.id))")
      }
      let rows: [OrderRowDTO] = try await request
        .order("created_at", ascending: false).order("id", ascending: false)
        // Lines in the order `rpc/my_order` returns them (an embed has no default order).
        .order("created_at", referencedTable: "order_items").order("title", referencedTable: "order_items")
        .order("id", referencedTable: "order_items")
        .limit(KeysetPage.fetchLimit(limit)).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: \.cursor) { try $0.toDomain(media: media) }
    }
  }

  func get(id: String) async throws -> Order {
    try await withDataErrors {
      let dto: OrderDTO = try await client.rpc("my_order", params: OrderIdParamsDTO(pOrderId: id)).execute().value
      return dto.toDomain(media: media)
    }
  }

  /// `POST /functions/v1/checkout/orders/:id/confirm-payment`. A decline cancels the order (402).
  func confirmPayment(orderId: String, providerReference: String?) async throws -> Order {
    try await withDataErrors {
      let dto: OrderDTO = try await client.functions.invoke(
        "checkout/orders/\(orderId)/confirm-payment",
        options: FunctionInvokeOptions(body: ConfirmPaymentRequestDTO(providerReference: providerReference))
      )
      return dto.toDomain(media: media)
    }
  }
}
