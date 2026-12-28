//
//  Place.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

// TODO: - // Will replace the InfoCardModel in Details Screen
/// Text fields are already in the app's `ContentLanguage` (the mapper picks Arabic or English).
nonisolated struct Place: Identifiable, Hashable, Sendable {
  let id: String
  let name: String
  let subtitle: String
  let description: String
  let location: GeoLocation
  let category: PlaceCategory
  var images: [String] // URLs or bundled asset names
  var rating: Double
  var reviewCount: Int
  let keyFacts: [String]
  let openingHours: OpeningHours
  var pricing: Int
  let accessibility: Bool
  let createdAt: Date
  var updatedAt: Date
  /// Spoken description to stream, in the content language (English fallback); `nil` = none.
  var narrationURL: URL? = nil
  /// Stable URL-style key (`"petra"`); `nil` for in-memory sample places, whose `id` is already the slug.
  var slug: String? = nil
}

nonisolated struct GeoLocation: Hashable, Sendable {
  let latitude: Double
  let longitude: Double
  let address: String
  let city: String
}

nonisolated enum PlaceCategory: String, CaseIterable, Hashable, Sendable {
  case historical
  case cultural
  case natural
  case religious
  case entertainment
  case food
  case shopping
}

nonisolated struct OpeningHours: Hashable, Sendable {
  let monday: DaySchedule
  let tuesday: DaySchedule
  let wednesday: DaySchedule
  let thursday: DaySchedule
  let friday: DaySchedule
  let saturday: DaySchedule
  let sunday: DaySchedule
  /// Only for places that close for part of the year.
  var season: OpeningSeason? = nil
}

/// The part of the year a seasonal place is open, first and last day included.
nonisolated struct OpeningSeason: Hashable, Sendable {
  /// "MM-dd", e.g. "05-15"
  let from: String
  let to: String
}

nonisolated struct DaySchedule: Hashable, Sendable {
  let isOpen: Bool
  /// "HH:mm", e.g. "09:00"
  let openTime: String?
  let closeTime: String?
}
