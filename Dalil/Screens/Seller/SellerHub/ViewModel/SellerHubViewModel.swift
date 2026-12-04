//
//  SellerHubViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class SellerHubViewModel {

  enum State: Equatable {
    case loading
    /// Business user without a storefront yet.
    case onboarding
    case ready
    case failed(String)
  }

  enum ListingFilter: String, CaseIterable, Identifiable {
    case active, inactive
    var id: String { rawValue }
    var title: String { self == .active ? String(localized: "Active") : String(localized: "Hidden") }
  }

  // MARK: - Properties
  private(set) var state: State = .loading
  private(set) var profile: SellerProfile?
  private(set) var stats: SellerStats = .empty
  private(set) var products: [Product] = []
  private(set) var isLoadingMore = false
  var listingFilter: ListingFilter = .active

  /// Onboarding form
  var draft = SellerProfileDraft(storeName: "", bio: "", logoURL: nil, coverURL: nil, city: StoreCity.all[0])
  private(set) var showsValidation = false
  private(set) var isSaving = false
  var message: String?

  var draftIssues: [SellerProfileField: String] {
    showsValidation ? sellerService.profileIssues(draft) : [:]
  }

  var visibleProducts: [Product] {
    products.filter { $0.isActive == (listingFilter == .active) }
  }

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
    if profile == nil { state = .loading }
    do {
      guard let profile = try await sellerService.myProfile() else {
        state = .onboarding
        return
      }
      self.profile = profile
      async let stats = sellerService.stats()
      async let page = sellerService.myProducts(cursor: nil)
      let (loadedStats, firstPage) = try await (stats, page)
      self.stats = loadedStats
      products = firstPage.items
      nextCursor = firstPage.nextCursor
      state = .ready
    } catch is CancellationError {
      return
    } catch DataError.forbidden {
      state = .failed(String(localized: "The seller hub is for Business accounts. Register as a Business to sell on Dalil."))
    } catch {
      if profile == nil { state = .failed(error.localizedDescription) } else { message = error.localizedDescription }
    }
  }

  func loadMoreIfNeeded(after product: Product) async {
    guard product.id == products.last?.id, let cursor = nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    if let page = try? await sellerService.myProducts(cursor: cursor) {
      products += page.items
      nextCursor = page.nextCursor
    }
  }

  // MARK: - Actions

  func createStore() async {
    showsValidation = true
    guard sellerService.profileIssues(draft).isEmpty else { return }
    isSaving = true
    defer { isSaving = false }
    do {
      profile = try await sellerService.saveProfile(draft)
      await load()
    } catch {
      message = error.localizedDescription
    }
  }

  func setActive(_ isActive: Bool, for product: Product) async {
    do {
      let updated = try await sellerService.setActive(isActive, productId: product.id)
      if let index = products.firstIndex(where: { $0.id == product.id }) {
        products[index] = updated
      }
      stats.activeProducts += isActive ? 1 : -1
      stats.inactiveProducts += isActive ? -1 : 1
    } catch {
      message = error.localizedDescription
    }
  }
}
