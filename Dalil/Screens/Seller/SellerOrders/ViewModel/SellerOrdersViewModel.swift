//
//  SellerOrdersViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class SellerOrdersViewModel {

  // MARK: - Properties
  /// `nil` shows every order.
  var statusFilter: OrderStatus? = nil {
    didSet { if statusFilter != oldValue { Task { await load() } } }
  }
  private(set) var orders: [SellerOrder] = []
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  private(set) var hasLoaded = false
  private(set) var errorMessage: String?
  /// Order id currently being updated.
  private(set) var updatingOrderId: String?
  private(set) var updateCount = 0
  var message: String?

  static let filters: [OrderStatus?] = [nil, .paid, .shipped, .delivered, .cancelled]

  // MARK: - Dependencies
  private let sellerService: SellerServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?

  // MARK: - Init
  init(sellerService: SellerServiceProtocol) {
    self.sellerService = sellerService
  }

  // MARK: - Load
  func load() async {
    if !hasLoaded { isLoading = true }
    errorMessage = nil
    defer { isLoading = false }
    let filter = statusFilter
    do {
      let page = try await sellerService.orders(status: filter, cursor: nil)
      guard filter == statusFilter else { return }
      orders = page.items
      nextCursor = page.nextCursor
      hasLoaded = true
    } catch is CancellationError {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMoreIfNeeded(after order: SellerOrder) async {
    guard order.id == orders.last?.id, let cursor = nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    if let page = try? await sellerService.orders(status: statusFilter, cursor: cursor) {
      orders += page.items
      nextCursor = page.nextCursor
    }
  }

  // MARK: - Actions
  func update(_ order: SellerOrder, to status: OrderStatus, trackingNumber: String? = nil) async {
    updatingOrderId = order.id
    defer { updatingOrderId = nil }
    do {
      let updated = try await sellerService.updateOrder(order, to: status, trackingNumber: trackingNumber)
      if let index = orders.firstIndex(where: { $0.id == order.id }) {
        if let statusFilter, updated.status != statusFilter {
          orders.remove(at: index)
        } else {
          orders[index] = updated
        }
      }
      updateCount += 1
    } catch {
      message = error.localizedDescription
    }
  }
}
