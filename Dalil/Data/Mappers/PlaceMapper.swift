//
//  PlaceMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PlaceRowDTO {
  /// Unknown categories (added server-side later) map to `.cultural` instead of failing the whole page.
  func toDomain(media: StorageMedia) throws -> Place {
    Place(
      id: id,
      name: name,
      subtitle: subtitle,
      description: description,
      location: GeoLocation(latitude: latitude, longitude: longitude, address: address, city: city),
      category: PlaceCategory(rawValue: category) ?? .cultural,
      images: media.displayURLs(for: images, in: .placeImages),
      rating: rating,
      reviewCount: reviewCount,
      keyFacts: keyFacts,
      openingHours: openingHours.toDomain(),
      pricing: pricing,
      accessibility: accessibility,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt),
      slug: slug
    )
  }

  var cursor: CreatedAtCursor { CreatedAtCursor(createdAt: createdAt, id: id) }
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

nonisolated extension ARExperienceRowDTO {
  func toDomain() -> ARExperience {
    ARExperience(id: id, placeId: placeId, title: title, subtitle: subtitle, modelSource: modelSource, initialSize: Float(initialSize))
  }

  /// Unknown kinds, or a remote reference that isn't a URL, degrade to the placeholder model.
  var modelSource: ARModelSource {
    switch (modelKind, modelReference) {
    case ("bundled", let fileName?) where !fileName.isEmpty:
      return .bundled(fileName: fileName)
    case ("remote", let reference?):
      guard let url = URL(string: reference), url.scheme != nil else { return .placeholder }
      return .remote(url: url)
    default:
      return .placeholder
    }
  }
}
