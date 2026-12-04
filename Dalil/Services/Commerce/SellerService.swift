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
      issues[.storeName] = String(localized: "Store names are \(SellerProfileDraft.storeNameLength.lowerBound)–\(SellerProfileDraft.storeNameLength.upperBound) characters.")
    }
    if draft.bio.count > SellerProfileDraft.maxBioLength {
      issues[.bio] = String(localized: "Keep your story under \(SellerProfileDraft.maxBioLength) characters.")
    }
    if draft.city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      issues[.city] = String(localized: "Choose where you're based.")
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
      issues[.category] = String(localized: "Pick a category for \(draft.kind.pluralTitle.lowercased()).")
    }
    let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ProductDraft.titleLength.contains(title.count) {
      issues[.title] = String(localized: "Titles are \(ProductDraft.titleLength.lowerBound)–\(ProductDraft.titleLength.upperBound) characters.")
    }
    let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
    if description.count < 20 {
      issues[.description] = String(localized: "Tell buyers a little more (at least 20 characters).")
    } else if description.count > ProductDraft.maxDescriptionLength {
      issues[.description] = String(localized: "Descriptions can be at most \(ProductDraft.maxDescriptionLength) characters.")
    }
    if draft.priceMinor <= 0 {
      issues[.price] = String(localized: "Enter a price above zero.")
    }
    if !ProductDraft.allowedCurrencies.contains(draft.currency.uppercased()) {
      issues[.price] = String(localized: "Prices can be in \(ProductDraft.allowedCurrencies.joined(separator: ", ")).")
    }
    if let stock = draft.stock {
      if draft.kind != .physical {
        issues[.stock] = String(localized: "Only physical items track stock.")
      } else if stock < 0 {
        issues[.stock] = String(localized: "Stock can't be negative.")
      }
    }
    if imageCount == 0 {
      issues[.photos] = String(localized: "Add at least one photo.")
    } else if imageCount > ProductDraft.maxImages {
      issues[.photos] = String(localized: "You can add up to \(ProductDraft.maxImages) photos.")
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
      throw CommerceError.invalid(reason: String(localized: "This order can't be marked \(status.title.lowercased())."))
    }
    let tracking = trackingNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
    return try await repository.updateOrder(
      orderId: order.orderId,
      SellerOrderUpdate(status: status, trackingNumber: tracking?.isEmpty == true ? nil : tracking)
    )
  }

  // MARK: - Stats

  /// Server-computed (`GET /me/seller/stats`), so it covers every order, not just the first page.
  func stats() async throws -> SellerStats {
    try await repository.stats()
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
