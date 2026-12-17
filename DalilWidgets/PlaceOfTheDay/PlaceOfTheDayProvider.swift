//
//  PlaceOfTheDayProvider.swift
//  DalilWidgets
//
//  Created by Muath Omarieh on 17/12/2026.
//

import UIKit
import WidgetKit

struct PlaceOfTheDayEntry: TimelineEntry {
  let date: Date
  /// `nil` before the app has saved any places: the widget invites the user to open Dalil.
  let place: WidgetPlace?
  let photo: UIImage?

  /// The widget gallery's preview: Petra with a bundled photo.
  static let sample = PlaceOfTheDayEntry(
    date: .now,
    place: WidgetPlace(id: "petra", name: String(localized: "Petra"), subtitle: String(localized: "The Rose City"),
                       city: String(localized: "Petra"), imageFile: nil),
    photo: UIImage(named: "petra-monastery-above")
  )
}

/// One entry now and one at each of the next midnights, so the place changes with the day even if
/// the app isn't opened.
struct PlaceOfTheDayProvider: TimelineProvider {

  func placeholder(in context: Context) -> PlaceOfTheDayEntry {
    .sample
  }

  func getSnapshot(in context: Context, completion: @escaping (PlaceOfTheDayEntry) -> Void) {
    let entry = entry(for: .now)
    completion(context.isPreview && entry.place == nil ? .sample : entry)
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PlaceOfTheDayEntry>) -> Void) {
    let calendar = Calendar.current
    var entries = [entry(for: .now)]
    var day = calendar.startOfDay(for: .now)
    for _ in 0..<3 {
      guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
      day = next
      entries.append(entry(for: day))
    }
    completion(Timeline(entries: entries, policy: .atEnd))
  }

  // MARK: - Private Methods
  private func entry(for date: Date) -> PlaceOfTheDayEntry {
    let place = WidgetShared.loadSnapshot()?.placeOfTheDay(on: date)
    let photo = place?.imageFile
      .flatMap(WidgetShared.imageURL(named:))
      .flatMap { UIImage(contentsOfFile: $0.path()) }
    return PlaceOfTheDayEntry(date: date, place: place, photo: photo)
  }
}
