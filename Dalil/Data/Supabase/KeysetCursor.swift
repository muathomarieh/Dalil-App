//
//  KeysetCursor.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation

/// The opaque `Page.nextCursor` string: the last row's sort-key values as base64url JSON.
/// ViewModels only pass it back; repositories decode it into the keyset filter / RPC arguments.
nonisolated enum KeysetCursor {

  static func encode<Value: Encodable>(_ value: Value) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let data = (try? encoder.encode(value)) ?? Data()
    return data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  /// `nil`/empty → first page (`nil`). Garbage → `DataError.validation` (API.md: invalid cursor is a 400).
  static func decode<Value: Decodable>(_ type: Value.Type, from cursor: String?) throws -> Value? {
    guard let cursor, !cursor.isEmpty else { return nil }
    var base64 = cursor.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
    guard let data = Data(base64Encoded: base64), let value = try? JSONDecoder().decode(Value.self, from: data) else {
      throw DataError.validation(reason: "This list is out of date. Pull to refresh.")
    }
    return value
  }
}

/// Keyset on `(created_at desc, id desc)`. `createdAt` is the row's raw timestamp text, so the
/// microseconds Postgres stores survive the round trip (a `Date` would drop them and repeat rows).
nonisolated struct CreatedAtCursor: Codable, Hashable, Sendable {
  let createdAt: String
  let id: String

  init(createdAt: String, id: String) {
    self.createdAt = PostgresTimestamp.normalized(createdAt)
    self.id = id
  }
}

/// `list_posts` cursor. `newest` carries `(createdAt, id)`; `trending` also the 7-day window end
/// and the row's score, so likes arriving mid-scroll never skip or repeat rows.
nonisolated struct PostsCursor: Codable, Hashable, Sendable {
  let sort: String
  let createdAt: String
  let id: String
  let score: Int?
  let windowEnd: String?
}

/// Product browse cursor: the sort key value of the last row (`createdAt`, `priceMinor` or
/// `popularity`, as text) plus its id.
nonisolated struct ProductsCursor: Codable, Hashable, Sendable {
  let sort: String
  let value: String
  let id: String
}

/// Timestamps exactly as PostgREST prints them (`2026-11-20T10:15:00.123456+00:00`).
nonisolated enum PostgresTimestamp {

  /// UTC `+00:00` → `Z`, so the value never needs `+` escaping inside a filter.
  static func normalized(_ raw: String) -> String {
    raw.hasSuffix("+00:00") ? String(raw.dropLast(6)) + "Z" : raw
  }

  /// Parses any ISO-8601 variant Postgres emits (0–6 fractional digits, `Z` or `±hh:mm`).
  static func date(from raw: String) -> Date? {
    if let date = JSONCoding.parseDate(raw) { return date }
    // Trim the fraction to milliseconds (Foundation's ISO parser is picky about longer fractions).
    guard let dot = raw.firstIndex(of: ".") else { return nil }
    let fractionStart = raw.index(after: dot)
    let zoneStart = raw[fractionStart...].firstIndex { !$0.isNumber } ?? raw.endIndex
    let digits = raw[fractionStart..<zoneStart].prefix(3)
    let zone = raw[zoneStart...]
    let trimmed = raw[..<dot] + (digits.isEmpty ? "" : "." + digits) + (zone.isEmpty ? "Z" : zone)
    return JSONCoding.parseDate(String(trimmed))
  }

  /// `Date` for a row timestamp; an unparsable value is a decoding error, never "now".
  static func require(_ raw: String) throws -> Date {
    guard let date = date(from: raw) else { throw DataError.decoding }
    return date
  }
}

/// Builds `Page<T>` from keyset rows. Repositories ask for one row more than the page size, so
/// `nextCursor` is `nil` exactly on the last page (no trailing empty request).
nonisolated enum KeysetPage {

  /// API.md caps a page at 50 rows; the extra probe row must fit under that cap too.
  static func pageSize(_ limit: Int) -> Int { min(max(limit, 1), 49) }

  static func fetchLimit(_ limit: Int) -> Int { pageSize(limit) + 1 }

  static func make<Row, Item: Sendable, Cursor: Encodable>(
    rows: [Row],
    limit: Int,
    cursor: (Row) -> Cursor,
    transform: (Row) throws -> Item
  ) throws -> Page<Item> {
    let size = pageSize(limit)
    let pageRows = Array(rows.prefix(size))
    let next = rows.count > size ? pageRows.last.map { KeysetCursor.encode(cursor($0)) } : nil
    return Page(items: try pageRows.map(transform), nextCursor: next)
  }
}
