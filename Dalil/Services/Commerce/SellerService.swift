//
//  SellerService.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Business sellers: storefront, listings (with photo upload) and order fulfilment.
final class SellerService: SellerServiceProtocol {

  // MARK: - Dependencies
  private let repository: SellerRepositoryProtocol
  private let uploads: UploadRepositoryProtocol

  // MARK: - Init
  init(repository: SellerRepositoryProtocol, uploads: UploadRepositoryProtocol) {
    self.repository = repository
    self.uploads = uploads
  }

  // MARK: - Profile

  func myProfile() async throws -> SellerProfile? {
    do {
      return try await repository.myProfile()
    } catch DataError.notFound {
      return nil
    }
  }

  func profileIssues(_ draft: SellerProfileDraft) -> [SellerProfileField: String] {
    var issues: [SellerProfileField: String] = [:]
    let name = draft.storeName.trimmingCharacters(in: .whitespacesAndNewlines)
    if !SellerProfileDraft.storeNameLength.contains(name.count) {
      issues[.storeName] = "Store names are \(SellerProfileDraft.storeNameLength.lowerBound)–\(SellerProfileDraft.storeNameLength.upperBound) characters."
    }
    if draft.bio.count > SellerProfileDraft.maxBioLength {
      issues[.bio] = "Keep your story under \(SellerProfileDraft.maxBioLength) characters."
    }
    if draft.city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      issues[.city] = "Choose where you're based."
    }
    return issues
  }

  func saveProfile(_ draft: SellerProfileDraft) async throws -> SellerProfile {
    if let issue = profileIssues(draft).first {
      throw CommerceError.invalid(reason: issue.value)
    }
    var draft = draft
    draft.storeName = draft.storeName.trimmingCharacters(in: .whitespacesAndNewlines)
    draft.bio = draft.bio.trimmingCharacters(in: .whitespacesAndNewlines)
    return try await repository.upsertProfile(draft)
  }

  // MARK: - Products

  func myProducts(cursor: String?) async throws -> Page<Product> {
    try await repository.myProducts(cursor: cursor, limit: Page<Product>.defaultLimit)
  }

  /// Mirrors the server rules (docs/API.md §7.3) so sellers get feedback before photos upload.
  func productIssues(_ draft: ProductDraft, imageCount: Int) -> [ProductField: String] {
    var issues: [ProductField: String] = [:]
    if !ProductKind.sellerKinds.contains(draft.kind) {
      issues[.kind] = CommerceError.digitalNotAllowedForSellers.errorDescription
    }
    if draft.category.kind != draft.kind {
      issues[.category] = "Pick a category for \(draft.kind.pluralTitle.lowercased())."
    }
    let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ProductDraft.titleLength.contains(title.count) {
      issues[.title] = "Titles are \(ProductDraft.titleLength.lowerBound)–\(ProductDraft.titleLength.upperBound) characters."
    }
    let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
    if description.count < 20 {
      issues[.description] = "Tell buyers a little more (at least 20 characters)."
    } else if description.count > ProductDraft.maxDescriptionLength {
      issues[.description] = "Descriptions can be at most \(ProductDraft.maxDescriptionLength) characters."
    }
    if draft.priceMinor <= 0 {
      issues[.price] = "Enter a price above zero."
    }
    if !ProductDraft.allowedCurrencies.contains(draft.currency.uppercased()) {
      issues[.price] = "Prices can be in \(ProductDraft.allowedCurrencies.joined(separator: ", "))."
    }
    if let stock = draft.stock {
      if draft.kind != .physical {
        issues[.stock] = "Only physical items track stock."
      } else if stock < 0 {
        issues[.stock] = "Stock can't be negative."
      }
    }
    if imageCount == 0 {
      issues[.photos] = "Add at least one photo."
    } else if imageCount > ProductDraft.maxImages {
      issues[.photos] = "You can add up to \(ProductDraft.maxImages) photos."
    }
    return issues
  }

  func createProduct(_ draft: ProductDraft, images: [ImageUpload]) async throws -> Product {
    var draft = try validated(draft, imageCount: images.count)
    draft.imageURLs = try await upload(images)
    return try await repository.createProduct(draft)
  }

  func updateProduct(id: String, _ draft: ProductDraft, keptImageURLs: [String], newImages: [ImageUpload]) async throws -> Product {
    let draft = try validated(draft, imageCount: keptImageURLs.count + newImages.count)
    let imageURLs = keptImageURLs + (try await upload(newImages))
    let update = ProductUpdate(
      kind: draft.kind, category: draft.category, title: draft.title, description: draft.description,
      priceMinor: draft.priceMinor, currency: draft.currency, imageURLs: imageURLs, stock: draft.stock,
      placeId: draft.placeId, city: draft.city, isActive: nil
    )
    return try await repository.updateProduct(id: id, update)
  }

  func setActive(_ isActive: Bool, productId: String) async throws -> Product {
    try await repository.updateProduct(id: productId, ProductUpdate(isActive: isActive))
  }

  // MARK: - Orders

  func orders(status: OrderStatus?, cursor: String?) async throws -> Page<SellerOrder> {
    try await repository.orders(status: status, cursor: cursor, limit: Page<SellerOrder>.defaultLimit)
  }

  func updateOrder(_ order: SellerOrder, to status: OrderStatus, trackingNumber: String?) async throws -> SellerOrder {
    guard order.allowedTransitions.contains(status) else {
      throw CommerceError.invalid(reason: "This order can't be marked \(status.title.lowercased()).")
    }
    let tracking = trackingNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
    return try await repository.updateOrder(
      orderId: order.orderId,
      SellerOrderUpdate(status: status, trackingNumber: tracking?.isEmpty == true ? nil : tracking)
    )
  }

  // MARK: - Stats

  /// Computed from the first pages of products and orders.
  // TODO: - Phase 3: replace with a server-side `GET /me/seller/stats` once it's in docs/API.md.
  func stats() async throws -> SellerStats {
    async let productsPage = repository.myProducts(cursor: nil, limit: 50)
    async let ordersPage = repository.orders(status: nil, cursor: nil, limit: 50)
    let (products, orders) = try await (productsPage.items, ordersPage.items)

    let monthStart = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .distantPast
    let earning: Set<OrderStatus> = [.paid, .shipped, .delivered]
    let revenueMinor = orders
      .filter { $0.createdAt >= monthStart && earning.contains($0.status) }
      .reduce(0) { $0 + $1.subtotalMinor }

    return SellerStats(
      activeProducts: products.filter(\.isActive).count,
      inactiveProducts: products.filter { !$0.isActive }.count,
      openOrders: orders.filter(\.isOpen).count,
      revenueThisMonth: Money(minorUnits: revenueMinor, currency: orders.first?.currency ?? Money.defaultCurrency)
    )
  }

  // MARK: - Helpers

  private func validated(_ draft: ProductDraft, imageCount: Int) throws -> ProductDraft {
    guard draft.kind != .digital else { throw CommerceError.digitalNotAllowedForSellers }
    if let issue = productIssues(draft, imageCount: imageCount).sorted(by: { $0.key.rawValue < $1.key.rawValue }).first {
      throw CommerceError.invalid(reason: issue.value)
    }
    var draft = draft
    draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    draft.description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
    return draft
  }

  private func upload(_ images: [ImageUpload]) async throws -> [String] {
    var urls: [String] = []
    for image in images {
      urls.append(try await uploads.upload(image, kind: .product))
    }
    return urls
  }
}
