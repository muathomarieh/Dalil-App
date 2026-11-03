//
//  OrdersViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class OrdersViewModel {

  // MARK: - Properties
  private(set) var orders: [Order] = []
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  private(set) var hasLoaded = false
  private(set) var errorMessage: String?

  // MARK: - Dependencies
  private let orderService: OrderServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?

  // MARK: - Init
  init(orderService: OrderServiceProtocol) {
    self.orderService = orderService
  }

  // MARK: - Load
  func load() async {
    if !hasLoaded { isLoading = true }
    errorMessage = nil
    defer { isLoading = false }
    do {
      let page = try await orderService.orders(cursor: nil)
      orders = page.items
      nextCursor = page.nextCursor
      hasLoaded = true
    } catch is CancellationError {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMoreIfNeeded(after order: Order) async {
    guard order.id == orders.last?.id, let cursor = nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    if let page = try? await orderService.orders(cursor: cursor) {
      orders += page.items
      nextCursor = page.nextCursor
    }
  }
}
