//
//  WidgetSnapshot.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

/// A place as the Home Screen widgets show it.
nonisolated struct WidgetPlace: Codable, Hashable, Sendable {
  let id: String
  let name: String
  let subtitle: String
  let city: String
  /// A small copy of the place's first photo in the shared container (`WidgetShared.imageURL(named:)`);
  /// `nil` until the app has saved one.
  var imageFile: String?
}

/// What the app last told the widgets, saved as JSON in the App Group container. The widgets never
/// go to the network: they show this, and the app refreshes it whenever it opens.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
  var places: [WidgetPlace]
  var updatedAt: Date

  /// Place of the Day: the same for everyone all day, a different one each day.
  func placeOfTheDay(on date: Date, calendar: Calendar = .current) -> WidgetPlace? {
    guard !places.isEmpty else { return nil }
    // Whole days since a fixed start, counted in the calendar's time zone (so it turns at local midnight).
    let start = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
    let day = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
    let index = ((day % places.count) + places.count) % places.count
    return places.sorted { $0.id < $1.id }[index]
  }
}

/// The App Group container the app and the widget extension share.
nonisolated enum WidgetShared {
  static let appGroup = "group.com.eightbitbiss.Dalil"
  /// `WidgetKit` kinds, so the app can reload one widget.
  static let placeOfTheDayKind = "PlaceOfTheDay"

  static var containerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
  }

  static func imageURL(named file: String) -> URL? {
    containerURL?.appending(path: file)
  }

  /// The last snapshot the app saved; `nil` before the first one (or without the App Group).
  static func loadSnapshot() -> WidgetSnapshot? {
    guard let url = containerURL?.appending(path: "widget-snapshot.json"),
          let data = try? Data(contentsOf: url) else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try? decoder.decode(WidgetSnapshot.self, from: data)
  }

  static func save(_ snapshot: WidgetSnapshot) throws {
    guard let url = containerURL?.appending(path: "widget-snapshot.json") else { return }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    try encoder.encode(snapshot).write(to: url, options: .atomic)
  }
}
