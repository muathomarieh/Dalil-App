//
//  OrderDetailViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class OrderDetailViewModel {

  // MARK: - Properties
  let orderId: String
  private(set) var order: Order?
  private(set) var errorMessage: String?

  // MARK: - Dependencies
  private let orderService: OrderServiceProtocol

  // MARK: - Init
  init(orderId: String, orderService: OrderServiceProtocol) {
    self.orderId = orderId
    self.orderService = orderService
  }

  // MARK: - Load
  func load() async {
    errorMessage = nil
    do {
      order = try await orderService.order(id: orderId)
    } catch is CancellationError {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
