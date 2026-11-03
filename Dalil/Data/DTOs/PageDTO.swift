//
//  PageDTO.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Wire shape of `Page<T>`: `{ "items": [T], "nextCursor": String? }`.
nonisolated struct PageDTO<Item: Decodable & Sendable>: Decodable, Sendable {
  let items: [Item]
  let nextCursor: String?
}
