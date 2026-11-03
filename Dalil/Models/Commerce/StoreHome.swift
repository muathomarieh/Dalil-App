//
//  StoreHome.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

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
