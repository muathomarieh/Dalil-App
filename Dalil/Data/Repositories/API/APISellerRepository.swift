//
//  APISellerRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APISellerRepository: SellerRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func myProfile() async throws -> SellerProfile {
    try await client.send(StoreEndpoints.mySeller).toDomain()
  }

  func upsertProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile {
    try await client.send(StoreEndpoints.upsertSeller(UpsertSellerRequestDTO(draft))).toDomain()
  }

  func myProducts(cursor: String?, limit: Int) async throws -> Page<Product> {
    try await client.send(StoreEndpoints.myProducts(cursor: cursor, limit: limit)).toDomain { $0.toDomain() }
  }

  func createProduct(_ draft: ProductDraft) async throws -> Product {
    try await client.send(StoreEndpoints.createProduct(CreateProductRequestDTO(draft))).toDomain()
  }

  func updateProduct(id: String, _ update: ProductUpdate) async throws -> Product {
    try await client.send(StoreEndpoints.updateProduct(id: id, UpdateProductRequestDTO(update))).toDomain()
  }

  func deleteProduct(id: String) async throws {
    _ = try await client.send(StoreEndpoints.deleteProduct(id: id))
  }

  func orders(status: OrderStatus?, cursor: String?, limit: Int) async throws -> Page<SellerOrder> {
    let endpoint = StoreEndpoints.sellerOrders(status: status?.rawValue, cursor: cursor, limit: limit)
    return try await client.send(endpoint).toDomain { $0.toDomain() }
  }

  func updateOrder(orderId: String, _ update: SellerOrderUpdate) async throws -> SellerOrder {
    try await client.send(StoreEndpoints.updateSellerOrder(orderId: orderId, UpdateSellerOrderRequestDTO(update))).toDomain()
  }

  func stats() async throws -> SellerStats {
    try await client.send(StoreEndpoints.sellerStats).toDomain()
  }
}
