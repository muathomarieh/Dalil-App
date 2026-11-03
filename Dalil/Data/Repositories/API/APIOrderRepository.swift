//
//  APIOrderRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIOrderRepository: OrderRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func create(shippingAddress: Address?, idempotencyKey: String) async throws -> CheckoutResult {
    let body = CreateOrderRequestDTO(shippingAddress: shippingAddress.map(AddressDTO.init), idempotencyKey: idempotencyKey)
    return try await client.send(StoreEndpoints.createOrder(body)).toDomain()
  }

  func list(cursor: String?, limit: Int) async throws -> Page<Order> {
    try await client.send(StoreEndpoints.orders(cursor: cursor, limit: limit)).toDomain { $0.toDomain() }
  }

  func get(id: String) async throws -> Order {
    try await client.send(StoreEndpoints.order(id: id)).toDomain()
  }

  func confirmPayment(orderId: String, providerReference: String?) async throws -> Order {
    try await client.send(StoreEndpoints.confirmPayment(orderId: orderId, providerReference: providerReference)).toDomain()
  }
}
