//
//  Place+Display.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// Presentation helpers for places, shared by Home and Details.

// MARK: - Place
extension Place {

  /// "06:00–18:00" for today, or "Closed".
  var todaysHours: String { hours(on: Date()) }

  func hours(on date: Date) -> String {
    if let season = openingHours.season, !season.contains(date) { return String(localized: "Closed") }
    let schedule: DaySchedule
    switch Calendar.current.component(.weekday, from: date) {
    case 1: schedule = openingHours.sunday
    case 2: schedule = openingHours.monday
    case 3: schedule = openingHours.tuesday
    case 4: schedule = openingHours.wednesday
    case 5: schedule = openingHours.thursday
    case 6: schedule = openingHours.friday
    default: schedule = openingHours.saturday
    }
    return schedule.hoursText
  }

  /// "Free" or "JOD 50", formatted for the current locale. A restaurant has no ticket, but isn't free.
  var priceText: String {
    guard pricing == 0 else { return pricing.formatted(.currency(code: "JOD").precision(.fractionLength(0))) }
    return category == .food ? String(localized: "Menu prices") : String(localized: "Free")
  }
}

extension OpeningSeason {
  func contains(_ date: Date) -> Bool {
    let day = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
    let today = String(format: "%02d-%02d", day.month ?? 1, day.day ?? 1)
    return from <= to ? (from...to).contains(today) : today >= from || today <= to
  }

  /// "Open from 15 May to 15 September", or nil when a date can't be read.
  var text: String? {
    guard let start = Self.dayAndMonth(from), let end = Self.dayAndMonth(to) else { return nil }
    return String(localized: "Open from \(start) to \(end)", comment: "The season of a place, e.g. from 15 May to 15 September")
  }

  private static func dayAndMonth(_ text: String) -> String? {
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.dateFormat = "MM-dd"
    guard let date = parser.date(from: text) else { return nil }
    return date.formatted(.dateTime.day().month(.wide).locale(.app))
  }
}

extension DaySchedule {
  /// "06:00–18:00", "24 hours" or "Closed".
  var hoursText: String {
    guard isOpen, let openTime, let closeTime else { return String(localized: "Closed") }
    if openTime == "00:00", closeTime == "24:00" { return String(localized: "24 hours") }
    return Self.timeRange(open: openTime, close: closeTime)
  }

  /// "06:00" + "18:00" → "06:00–18:00" in the user's locale (12/24 h, digits). Falls back to the raw text.
  static func timeRange(open: String, close: String) -> String {
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.dateFormat = "HH:mm"
    guard let start = parser.date(from: open), let end = parser.date(from: close) else { return "\(open)–\(close)" }
    let style = Date.FormatStyle(date: .omitted, time: .shortened)
    return "\(start.formatted(style))–\(end.formatted(style))"
  }
}

extension PlaceCategory {
  var title: String {
    switch self {
    case .historical: String(localized: "Historical")
    case .cultural: String(localized: "Cultural")
    case .natural: String(localized: "Natural")
    case .religious: String(localized: "Religious")
    case .entertainment: String(localized: "Entertainment")
    case .food: String(localized: "Food", comment: "Place category")
    case .shopping: String(localized: "Shopping")
    }
  }

  var icon: String {
    switch self {
    case .historical: return "building.columns"
    case .cultural: return "theatermasks"
    case .natural: return "leaf"
    case .religious: return "moon.stars"
    case .entertainment: return "sparkles"
    case .food: return "fork.knife"
    case .shopping: return "bag"
    }
  }
}

extension PlaceCategory: Identifiable {
  nonisolated var id: String { rawValue }
}
