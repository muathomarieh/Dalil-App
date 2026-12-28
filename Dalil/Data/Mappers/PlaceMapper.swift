//
//  PlaceMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated extension PlaceRowDTO {
  /// Unknown categories (added server-side later) map to `.cultural` instead of failing the whole page.
  /// Texts and narration are picked for `language`: the `*_ar` columns for Arabic, falling back to English.
  func toDomain(media: StorageMedia, language: ContentLanguage = .current) throws -> Place {
    Place(
      id: id,
      name: language.pick(name, arabic: nameAr),
      subtitle: language.pick(subtitle, arabic: subtitleAr),
      description: language.pick(description, arabic: descriptionAr),
      location: GeoLocation(
        latitude: latitude,
        longitude: longitude,
        address: language.pick(address, arabic: addressAr),
        city: language.pick(city, arabic: cityAr)
      ),
      category: PlaceCategory(rawValue: category) ?? .cultural,
      images: media.displayURLs(for: images, in: .placeImages),
      rating: rating,
      reviewCount: reviewCount,
      keyFacts: language.pick(keyFacts, arabic: keyFactsAr),
      openingHours: openingHours.toDomain(),
      pricing: pricing,
      accessibility: accessibility,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt),
      narrationURL: language.pick(Self.absoluteURL(narrationUrlEn), arabic: Self.absoluteURL(narrationUrlAr)),
      slug: slug
    )
  }

  /// Only absolute URLs can be streamed; anything else counts as missing.
  private static func absoluteURL(_ string: String?) -> URL? {
    guard let string, let url = URL(string: string), url.scheme != nil else { return nil }
    return url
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
      sunday: sunday.toDomain(),
      season: season.map { OpeningSeason(from: $0.from, to: $0.to) }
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
  func toDomain(language: ContentLanguage = .current) -> ARExperience {
    ARExperience(
      id: id,
      placeId: placeId,
      title: language.pick(title, arabic: titleAr),
      subtitle: language.pick(subtitle, arabic: subtitleAr),
      modelSource: modelSource,
      initialSize: Float(initialSize)
    )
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
