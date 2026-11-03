//
//  APICartRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APICartRepository: CartRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func cart() async throws -> Cart {
    try await client.send(StoreEndpoints.cart).toDomain()
  }

  func setQuantity(_ quantity: Int, productId: String) async throws -> Cart {
    try await client.send(StoreEndpoints.setCartItem(productId: productId, quantity: quantity)).toDomain()
  }

  func clear() async throws {
    _ = try await client.send(StoreEndpoints.clearCart)
  }
}
