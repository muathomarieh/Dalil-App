//
//  StoreHome.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// What the Store may offer right now (`GET /store/config`).
nonisolated struct StoreConfig: Hashable, Sendable {
  /// `false` while the server has no payment provider: the bag shows "Checkout coming soon".
  var checkoutEnabled: Bool
  var currencies: [String]

  static let `default` = StoreConfig(checkoutEnabled: true, currencies: ["EUR", "JOD", "USD"])
}

/// Curated sections of the Store tab (`GET /store/home`).
nonisolated struct StoreHome: Hashable, Sendable {
  var featured: [Product]
  var digital: [Product]
  var experiences: [Product]
  var souvenirs: [Product]
  var topSellers: [SellerProfile]

  static let empty = StoreHome(featured: [], digital: [], experiences: [], souvenirs: [], topSellers: [])

  var isEmpty: Bool {
    featured.isEmpty && digital.isEmpty && experiences.isEmpty && souvenirs.isEmpty && topSellers.isEmpty
  }
}
