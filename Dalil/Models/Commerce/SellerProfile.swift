//
//  SellerProfile.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// A Business user's storefront (`SellerProfile` in docs/API.md §7.1).
nonisolated struct SellerProfile: Identifiable, Hashable, Sendable {
  let id: String
  let userId: String
  var storeName: String
  var bio: String
  var logoURL: String?
  var coverURL: String?
  var city: String
  var rating: Double
  var reviewCount: Int
  var isVerified: Bool
  var productCount: Int
  let createdAt: Date

  /// The projection embedded in products.
  var summary: SellerSummary {
    SellerSummary(id: id, storeName: storeName, logoURL: logoURL, isVerified: isVerified)
  }
}

/// Seller as embedded in a `Product`.
nonisolated struct SellerSummary: Identifiable, Hashable, Sendable {
  let id: String
  let storeName: String
  let logoURL: String?
  let isVerified: Bool
}

/// Body of `PUT /me/seller` (create or update).
nonisolated struct SellerProfileDraft: Hashable, Sendable {
  var storeName: String
  var bio: String
  var logoURL: String?
  var coverURL: String?
  var city: String

  static let storeNameLength = 2...60
  static let maxBioLength = 500
}

/// Cities offered in pickers across the store (sellers, listings, filters).
nonisolated enum StoreCity {
  static let all = ["Amman", "Petra", "Wadi Rum", "Dead Sea", "Madaba", "Aqaba", "Jerash", "Salt"]
}
