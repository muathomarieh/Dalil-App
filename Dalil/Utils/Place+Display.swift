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
    guard schedule.isOpen, let open = schedule.openTime, let close = schedule.closeTime else { return "Closed" }
    return "\(open)–\(close)"
  }

  /// "Free" or "50 JOD".
  var priceText: String {
    pricing == 0 ? "Free" : "\(pricing) JOD"
  }
}

extension PlaceCategory {
  var title: String { rawValue.capitalized }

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
