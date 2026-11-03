//
//  StoreViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

/// Top-level filter chips on the Store tab.
enum StoreFilter: String, CaseIterable, Identifiable {
  case all, experiences, souvenirs, digital

  var id: String { rawValue }

  var title: String {
    switch self {
    case .all: return "All"
    case .experiences: return "Experiences"
    case .souvenirs: return "Souvenirs"
    case .digital: return "Digital"
    }
  }

  var symbolName: String {
    switch self {
    case .all: return "square.grid.2x2.fill"
    case .experiences: return ProductKind.experience.symbolName
    case .souvenirs: return ProductKind.physical.symbolName
    case .digital: return ProductKind.digital.symbolName
    }
  }

  var kind: ProductKind? {
    switch self {
    case .all: return nil
    case .experiences: return .experience
    case .souvenirs: return .physical
    case .digital: return .digital
    }
  }
}

@MainActor
@Observable
final class StoreViewModel {

  enum LoadState: Equatable {
    case idle, loading, loaded, failed(String)
  }

  // MARK: - Properties
  private(set) var home: StoreHome = .empty
  private(set) var homeState: LoadState = .idle

  var filter: StoreFilter = .all {
    didSet { if filter != oldValue { refinements.category = nil; reloadResults() } }
  }
  var searchText = "" {
    didSet { if searchText != oldValue { scheduleSearch() } }
  }
  /// Category / city / sort from the filter sheet.
  var refinements = ProductQuery()

  private(set) var results: [Product] = []
  private(set) var resultsState: LoadState = .idle
  private(set) var isLoadingMore = false
  private(set) var storeInfo: [String: AppStoreProductInfo] = [:]
  private(set) var isRestoring = false
  var message: String?

  /// Browsing a filtered list instead of the curated home.
  var isBrowsing: Bool {
    filter != .all || !trimmedSearch.isEmpty || refinements.refinementCount > 0
  }

  var cartCount: Int { cartService.itemCount }

  var query: ProductQuery {
    var query = refinements
    query.kind = filter.kind
    query.text = trimmedSearch.isEmpty ? nil : trimmedSearch
    return query
  }

  // MARK: - Dependencies
  private let storeService: StoreServiceProtocol
  private let cartService: CartServiceProtocol
  private let purchaseService: PurchaseServiceProtocol

  // MARK: - Private Properties
  private var nextCursor: String?
  private var searchTask: Task<Void, Never>?
  private var resultsTask: Task<Void, Never>?
  private var trimmedSearch: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

  // MARK: - Init
  init(storeService: StoreServiceProtocol, cartService: CartServiceProtocol, purchaseService: PurchaseServiceProtocol) {
    self.storeService = storeService
    self.cartService = cartService
    self.purchaseService = purchaseService
  }

  // MARK: - Loading

  func loadIfNeeded(isSignedIn: Bool) async {
    guard homeState == .idle else { return }
    await load(isSignedIn: isSignedIn)
  }

  /// Pull-to-refresh: home, results and cart badge.
  func load(isSignedIn: Bool) async {
    if home.isEmpty { homeState = .loading }
    do {
      home = try await storeService.home()
      homeState = .loaded
    } catch is CancellationError {
      return
    } catch {
      homeState = home.isEmpty ? .failed(error.localizedDescription) : .loaded
      if !home.isEmpty { message = error.localizedDescription }
    }
    if isBrowsing { await fetchResults(reset: true) }
    await sessionChanged(isSignedIn: isSignedIn)
    storeInfo = await purchaseService.storeInfo(for: home.digital + home.featured.filter(\.isDigital))
  }

  /// Keeps the cart badge and ownership in sync with the signed-in user.
  func sessionChanged(isSignedIn: Bool) async {
    guard isSignedIn else {
      cartService.reset()
      purchaseService.reset()
      return
    }
    try? await cartService.refresh()
    await purchaseService.refreshEntitlements()
  }

  // MARK: - Browse

  func applyRefinements(_ refinements: ProductQuery) {
    self.refinements = refinements
    reloadResults()
  }

  func clearBrowsing() {
    searchTask?.cancel()
    searchText = ""
    refinements = ProductQuery()
    filter = .all
    results = []
    resultsState = .idle
  }

  func loadMoreIfNeeded(after product: Product) async {
    guard product.id == results.last?.id, nextCursor != nil, !isLoadingMore else { return }
    isLoadingMore = true
    await fetchResults(reset: false)
    isLoadingMore = false
  }

  func retryResults() {
    reloadResults()
  }

  // MARK: - Digital

  func isOwned(_ product: Product) -> Bool {
    purchaseService.isOwned(product)
  }

  func displayPrice(for product: Product) -> String? {
    product.appStoreProductId.flatMap { storeInfo[$0]?.displayPrice }
  }

  func restorePurchases() async {
    isRestoring = true
    defer { isRestoring = false }
    do {
      try await purchaseService.restorePurchases()
      message = "Your purchases are up to date."
    } catch {
      message = error.localizedDescription
    }
  }

  // MARK: - Helpers

  private func scheduleSearch() {
    searchTask?.cancel()
    searchTask = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(300))
      guard !Task.isCancelled else { return }
      self?.reloadResults()
    }
  }

  private func reloadResults() {
    resultsTask?.cancel()
    guard isBrowsing else {
      results = []
      resultsState = .idle
      return
    }
    resultsTask = Task { [weak self] in
      await self?.fetchResults(reset: true)
    }
  }

  private func fetchResults(reset: Bool) async {
    let query = query
    if reset {
      resultsState = .loading
      nextCursor = nil
    }
    do {
      let page = try await storeService.browse(query, cursor: reset ? nil : nextCursor)
      guard query == self.query else { return }
      results = reset ? page.items : results + page.items
      nextCursor = page.nextCursor
      resultsState = .loaded
      let digital = page.items.filter(\.isDigital)
      if !digital.isEmpty {
        storeInfo.merge(await purchaseService.storeInfo(for: digital)) { $1 }
      }
    } catch is CancellationError {
      return
    } catch {
      if reset { resultsState = .failed(error.localizedDescription) } else { message = error.localizedDescription }
    }
  }
}
