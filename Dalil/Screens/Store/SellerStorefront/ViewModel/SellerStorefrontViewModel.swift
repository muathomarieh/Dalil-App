//
//  SellerStorefrontViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class SellerStorefrontViewModel {

  // MARK: - Properties
  let sellerId: String
  private(set) var seller: SellerProfile?
  private(set) var products: [Product] = []
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  private(set) var errorMessage: String?
  var kindFilter: ProductKind? {
    didSet { if kindFilter != oldValue { Task { await reloadProducts() } } }
  }

  /// Kinds this seller actually lists, for the segmented filter.
  private(set) var availableKinds: [ProductKind] = []

  // MARK: - Dependencies
  private let storeService: StoreServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?

  // MARK: - Init
  init(sellerId: String, storeService: StoreServiceProtocol) {
    self.sellerId = sellerId
    self.storeService = storeService
  }

  // MARK: - Load
  func load() async {
    if seller == nil { isLoading = true }
    errorMessage = nil
    defer { isLoading = false }
    do {
      async let seller = storeService.seller(id: sellerId)
      async let firstPage = storeService.browse(ProductQuery(sellerId: sellerId), cursor: nil)
      let (profile, page) = try await (seller, firstPage)
      self.seller = profile
      availableKinds = ProductKind.sellerKinds.filter { kind in page.items.contains { $0.kind == kind } }
      if kindFilter == nil {
        products = page.items
        nextCursor = page.nextCursor
      } else {
        await reloadProducts()
      }
    } catch is CancellationError {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMoreIfNeeded(after product: Product) async {
    guard product.id == products.last?.id, let cursor = nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    if let page = try? await storeService.browse(query, cursor: cursor) {
      products += page.items
      nextCursor = page.nextCursor
    }
  }

  // MARK: - Helpers

  private var query: ProductQuery {
    ProductQuery(kind: kindFilter, sellerId: sellerId)
  }

  private func reloadProducts() async {
    do {
      let page = try await storeService.browse(query, cursor: nil)
      products = page.items
      nextCursor = page.nextCursor
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
