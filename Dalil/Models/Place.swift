//
//  Place.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import SwiftUI

// TODO: - // Will replace the InfoCardModel in Details Screen
struct Place: Identifiable, Codable {
  var id: String?
  let name: String
  let subtitle: String
  let description: String // dis
  let location: GeoLocation //
  let category: PlaceCategory
  var images: [String] // URLs
  var rating: Double
  var reviewCount: Int
  let keyFacts: [String]
  let openingHours: OpeningHours //
  var pricing: Int //
  let accessibility: Bool //
  let createdAt: Date
  var updatedAt: Date
  var relatedAchievements: String
  
  var viewID: String {
    id ?? UUID().uuidString
  }
}

struct GeoLocation: Codable {
  let latitude: Double
  let longitude: Double
  let address: String
  let city: String
}

enum PlaceCategory: String, Codable {
  case historical
  case cultural
  case natural
  case religious
  case entertainment
  case food
  case shopping
}

struct OpeningHours: Codable {
  let monday: DaySchedule
  let tuesday: DaySchedule
  let wednesday: DaySchedule
  let thursday: DaySchedule
  let friday: DaySchedule
  let saturday: DaySchedule
  let sunday: DaySchedule
}

struct DaySchedule: Codable {
  let isOpen: Bool
  let openTime: String?
  let closeTime: String?
}
