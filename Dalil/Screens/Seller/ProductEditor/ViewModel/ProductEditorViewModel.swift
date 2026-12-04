//
//  ProductEditorViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Observation

/// A photo picked in the editor but not uploaded yet.
struct PendingPhoto: Identifiable, Hashable {
  let id = UUID()
  let upload: ImageUpload
}

@MainActor
@Observable
final class ProductEditorViewModel {

  // MARK: - Properties
  let productId: String?
  var isEditing: Bool { productId != nil }

  var kind: ProductKind = .physical {
    didSet { if category.kind != kind { category = ProductCategory.categories(for: kind)[0] } }
  }
  var category: ProductCategory = .crafts
  var title = ""
  var description = ""
  var priceText = ""
  var stockText = "1"
  var hasUnlimitedStock = false
  var city = StoreCity.all[0]

  private(set) var existingImageURLs: [String] = []
  private(set) var newPhotos: [PendingPhoto] = []
  private(set) var isActive = true

  private(set) var isLoading = false
  private(set) var isSaving = false
  private(set) var showsValidation = false
  /// Set after a successful save / hide so the screen can close.
  private(set) var didFinish = false
  var message: String?

  /// Stock is only tracked for physical goods (docs/API.md §7.3).
  var tracksStock: Bool { kind == .physical && !hasUnlimitedStock }

  var photoCount: Int { existingImageURLs.count + newPhotos.count }
  var remainingPhotoSlots: Int { max(0, ProductDraft.maxImages - photoCount) }

  var issues: [ProductField: String] {
    guard showsValidation else { return [:] }
    var issues = sellerService.productIssues(draft, imageCount: photoCount)
    if Money(parsing: priceText) == nil { issues[.price] = String(localized: "Enter a price like 12.500") }
    if tracksStock && Int(stockText) == nil { issues[.stock] = String(localized: "Enter how many you have.") }
    return issues
  }

  // MARK: - Dependencies
  private let sellerService: SellerServiceProtocol
  private let storeService: StoreServiceProtocol

  // MARK: - Init
  init(productId: String?, sellerService: SellerServiceProtocol, storeService: StoreServiceProtocol) {
    self.productId = productId
    self.sellerService = sellerService
    self.storeService = storeService
  }

  // MARK: - Load
  func load() async {
    guard let productId, title.isEmpty else { return }
    isLoading = true
    defer { isLoading = false }
    do {
      let product = try await storeService.product(id: productId)
      kind = product.kind == .digital ? .physical : product.kind
      category = product.category
      title = product.title
      description = product.description
      priceText = product.price.plainAmount()
      hasUnlimitedStock = product.stock == nil
      stockText = product.stock.map(String.init) ?? "1"
      city = product.city ?? city
      existingImageURLs = product.imageURLs
      isActive = product.isActive
    } catch {
      message = error.localizedDescription
    }
  }

  // MARK: - Photos

  func addPhotos(_ uploads: [ImageUpload]) {
    newPhotos += uploads.prefix(remainingPhotoSlots).map { PendingPhoto(upload: $0) }
  }

  func removeExistingImage(_ url: String) {
    existingImageURLs.removeAll { $0 == url }
  }

  func removeNewPhoto(_ photo: PendingPhoto) {
    newPhotos.removeAll { $0.id == photo.id }
  }

  // MARK: - Save

  func save() async {
    showsValidation = true
    guard issues.isEmpty else {
      message = String(localized: "Please fix the highlighted fields.")
      return
    }
    isSaving = true
    defer { isSaving = false }
    do {
      if let productId {
        _ = try await sellerService.updateProduct(
          id: productId, draft, keptImageURLs: existingImageURLs, newImages: newPhotos.map(\.upload)
        )
      } else {
        _ = try await sellerService.createProduct(draft, images: newPhotos.map(\.upload))
      }
      didFinish = true
    } catch {
      message = error.localizedDescription
    }
  }

  /// Hides the listing (soft delete) or shows it again.
  func toggleActive() async {
    guard let productId else { return }
    isSaving = true
    defer { isSaving = false }
    do {
      isActive = try await sellerService.setActive(!isActive, productId: productId).isActive
      didFinish = true
    } catch {
      message = error.localizedDescription
    }
  }

  // MARK: - Helpers

  private var draft: ProductDraft {
    ProductDraft(
      kind: kind,
      category: category,
      title: title,
      description: description,
      priceMinor: Money(parsing: priceText)?.minorUnits ?? 0,
      imageURLs: existingImageURLs,
      stock: tracksStock ? Int(stockText) : nil,
      placeId: nil,
      city: city
    )
  }
}
