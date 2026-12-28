//
//  PlaceDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Row of `public.places` (also the result rows of `rpc/search_places`).
nonisolated struct PlaceRowDTO: Codable, Sendable {
  static let columns = "id,name,name_ar,subtitle,subtitle_ar,description,description_ar,latitude,longitude,address,address_ar,city,city_ar,category,images,rating,review_count,key_facts,key_facts_ar,opening_hours,pricing,accessibility,narration_url_en,narration_url_ar,created_at,updated_at,slug"

  let id: String
  let name: String
  let subtitle: String
  let description: String
  let latitude: Double
  let longitude: Double
  let address: String
  let city: String
  let category: String
  /// Absolute URLs, asset-catalog names or `place-images` paths.
  let images: [String]
  let rating: Double
  let reviewCount: Int
  let keyFacts: [String]
  let openingHours: OpeningHoursDTO
  let pricing: Int
  let accessibility: Bool
  let createdAt: String
  let updatedAt: String
  // Arabic versions (nullable columns; `nil` = use the English value).
  var nameAr: String? = nil
  var subtitleAr: String? = nil
  var descriptionAr: String? = nil
  var addressAr: String? = nil
  var cityAr: String? = nil
  var keyFactsAr: [String]? = nil
  /// Public URLs of the `place-audio` MP3s.
  var narrationUrlEn: String? = nil
  var narrationUrlAr: String? = nil
  var slug: String? = nil

  enum CodingKeys: String, CodingKey {
    case id, name, subtitle, description, latitude, longitude, address, city, category, images, rating, pricing, accessibility
    case slug
    case reviewCount = "review_count"
    case keyFacts = "key_facts"
    case openingHours = "opening_hours"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case nameAr = "name_ar"
    case subtitleAr = "subtitle_ar"
    case descriptionAr = "description_ar"
    case addressAr = "address_ar"
    case cityAr = "city_ar"
    case keyFactsAr = "key_facts_ar"
    case narrationUrlEn = "narration_url_en"
    case narrationUrlAr = "narration_url_ar"
  }
}

/// `places.opening_hours` jsonb — camelCase inside the JSON, exactly API.md `OpeningHours`.
nonisolated struct OpeningHoursDTO: Codable, Sendable {
  let monday: DayScheduleDTO
  let tuesday: DayScheduleDTO
  let wednesday: DayScheduleDTO
  let thursday: DayScheduleDTO
  let friday: DayScheduleDTO
  let saturday: DayScheduleDTO
  let sunday: DayScheduleDTO
  var season: OpeningSeasonDTO? = nil
}

nonisolated struct OpeningSeasonDTO: Codable, Sendable {
  let from: String
  let to: String
}

nonisolated struct DayScheduleDTO: Codable, Sendable {
  let isOpen: Bool
  let openTime: String?
  let closeTime: String?
}

/// Body of `rpc/search_places` (keyset on `created_at desc, id desc`).
nonisolated struct SearchPlacesParamsDTO: Encodable, Sendable {
  let pQ: String?
  let pCategory: String?
  let pLimit: Int
  let pCursorCreatedAt: String?
  let pCursorId: String?

  enum CodingKeys: String, CodingKey {
    case pQ = "p_q"
    case pCategory = "p_category"
    case pLimit = "p_limit"
    case pCursorCreatedAt = "p_cursor_created_at"
    case pCursorId = "p_cursor_id"
  }
}

// MARK: - AR Experience

/// Row of `public.ar_experiences`. `model_kind` + `model_reference` map to `ARModelSource`.
nonisolated struct ARExperienceRowDTO: Codable, Sendable {
  static let columns = "id,place_id,title,title_ar,subtitle,subtitle_ar,model_kind,model_reference,initial_size"

  let id: String
  let placeId: String
  let title: String
  let subtitle: String
  /// `bundled` | `remote` | `placeholder`
  let modelKind: String
  /// Bundle file name (bundled) or absolute URL (remote); `nil` for placeholder.
  let modelReference: String?
  let initialSize: Double
  var titleAr: String? = nil
  var subtitleAr: String? = nil

  enum CodingKeys: String, CodingKey {
    case id, title, subtitle
    case placeId = "place_id"
    case modelKind = "model_kind"
    case modelReference = "model_reference"
    case initialSize = "initial_size"
    case titleAr = "title_ar"
    case subtitleAr = "subtitle_ar"
  }
}
