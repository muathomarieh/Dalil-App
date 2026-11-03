//
//  PageMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PageDTO {
  func toDomain<T: Sendable>(_ transform: (Item) -> T) -> Page<T> {
    Page(items: items.map(transform), nextCursor: nextCursor)
  }
}
