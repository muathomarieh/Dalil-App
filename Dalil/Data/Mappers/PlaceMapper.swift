//
//  PlaceMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PlaceDTO {
  /// Unknown categories (added server-side later) map to `.cultural` instead of failing the whole page.
  func toDomain() -> Place {
    Place(
      id: id,
      name: name,
      subtitle: subtitle,
      description: description,
      location: location.toDomain(),
      category: PlaceCategory(rawValue: category) ?? .cultural,
      images: images,
      rating: rating,
      reviewCount: reviewCount,
      keyFacts: keyFacts,
      openingHours: openingHours.toDomain(),
      pricing: pricing,
      accessibility: accessibility,
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

nonisolated extension GeoLocationDTO {
  func toDomain() -> GeoLocation {
    GeoLocation(latitude: latitude, longitude: longitude, address: address, city: city)
  }
}

nonisolated extension OpeningHoursDTO {
  func toDomain() -> OpeningHours {
    OpeningHours(
      monday: monday.toDomain(),
      tuesday: tuesday.toDomain(),
      wednesday: wednesday.toDomain(),
      thursday: thursday.toDomain(),
      friday: friday.toDomain(),
      saturday: saturday.toDomain(),
      sunday: sunday.toDomain()
    )
  }
}

nonisolated extension DayScheduleDTO {
  func toDomain() -> DaySchedule {
    DaySchedule(isOpen: isOpen, openTime: openTime, closeTime: closeTime)
  }
}

// MARK: - AR Experience

nonisolated extension ARExperienceDTO {
  func toDomain() -> ARExperience {
    ARExperience(id: id, placeId: placeId, title: title, subtitle: subtitle, modelSource: modelSource.toDomain(), initialSize: initialSize)
  }
}

nonisolated extension ARModelSourceDTO {
  /// An unparsable remote URL degrades to the placeholder model.
  func toDomain() -> ARModelSource {
    switch self {
    case .bundled(let fileName): return .bundled(fileName: fileName)
    case .remote(let url): return URL(string: url).map { .remote(url: $0) } ?? .placeholder
    case .placeholder: return .placeholder
    }
  }
}
