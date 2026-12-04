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
  var todaysHours: String {
    let schedule: DaySchedule
    switch Calendar.current.component(.weekday, from: Date()) {
    case 1: schedule = openingHours.sunday
    case 2: schedule = openingHours.monday
    case 3: schedule = openingHours.tuesday
    case 4: schedule = openingHours.wednesday
    case 5: schedule = openingHours.thursday
    case 6: schedule = openingHours.friday
    default: schedule = openingHours.saturday
    }
    guard schedule.isOpen, let open = schedule.openTime, let close = schedule.closeTime else { return String(localized: "Closed") }
    return DaySchedule.timeRange(open: open, close: close)
  }

  /// "Free" or "JOD 50", formatted for the current locale.
  var priceText: String {
    pricing == 0 ? String(localized: "Free") : pricing.formatted(.currency(code: "JOD").precision(.fractionLength(0)))
  }
}

extension DaySchedule {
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
