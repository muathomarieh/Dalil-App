//
//  Page.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// One page of a cursor-paginated list. `nextCursor == nil` means this is the last page.
nonisolated struct Page<Item: Sendable>: Sendable {
  let items: [Item]
  let nextCursor: String?

  var hasMore: Bool { nextCursor != nil }

  static var empty: Page<Item> { Page(items: [], nextCursor: nil) }

  func map<T: Sendable>(_ transform: (Item) throws -> T) rethrows -> Page<T> {
    Page<T>(items: try items.map(transform), nextCursor: nextCursor)
  }

  /// Default page size for list requests (the server caps it at 50).
  static var defaultLimit: Int { 20 }
}

extension Page: Equatable where Item: Equatable {}
