//
//  PlaceDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated struct PlaceDTO: Codable, Sendable {
  let id: String
  let name: String
  let subtitle: String
  let description: String
  let location: GeoLocationDTO
  let category: String
  let images: [String]
  let rating: Double
  let reviewCount: Int
  let keyFacts: [String]
  let openingHours: OpeningHoursDTO
  let pricing: Int
  let accessibility: Bool
  let createdAt: Date
  let updatedAt: Date
}

nonisolated struct GeoLocationDTO: Codable, Sendable {
  let latitude: Double
  let longitude: Double
  let address: String
  let city: String
}

nonisolated struct OpeningHoursDTO: Codable, Sendable {
  let monday: DayScheduleDTO
  let tuesday: DayScheduleDTO
  let wednesday: DayScheduleDTO
  let thursday: DayScheduleDTO
  let friday: DayScheduleDTO
  let saturday: DayScheduleDTO
  let sunday: DayScheduleDTO
}

nonisolated struct DayScheduleDTO: Codable, Sendable {
  let isOpen: Bool
  let openTime: String?
  let closeTime: String?
}

// MARK: - AR Experience

nonisolated struct ARExperienceDTO: Codable, Sendable {
  let id: String
  let placeId: String
  let title: String
  let subtitle: String
  let modelSource: ARModelSourceDTO
  let initialSize: Float
}

/// Accepts both a flat `{ "type": "remote", "url": "…" }` and Swift's synthesized
/// enum shape `{ "remote": { "url": "…" } }`. Unknown kinds fall back to `.placeholder`.
nonisolated enum ARModelSourceDTO: Codable, Sendable {
  case bundled(fileName: String)
  case remote(url: String)
  case placeholder

  private enum CodingKeys: String, CodingKey {
    case type, fileName, url, bundled, remote, placeholder
  }

  nonisolated private struct Payload: Codable {
    let fileName: String?
    let url: String?
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)

    if let type = try container.decodeIfPresent(String.self, forKey: .type) {
      switch type {
      case "bundled": self = .bundled(fileName: try container.decode(String.self, forKey: .fileName))
      case "remote": self = .remote(url: try container.decode(String.self, forKey: .url))
      default: self = .placeholder
      }
    } else if let payload = try container.decodeIfPresent(Payload.self, forKey: .bundled), let fileName = payload.fileName {
      self = .bundled(fileName: fileName)
    } else if let payload = try container.decodeIfPresent(Payload.self, forKey: .remote), let url = payload.url {
      self = .remote(url: url)
    } else {
      self = .placeholder
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .bundled(let fileName):
      try container.encode("bundled", forKey: .type)
      try container.encode(fileName, forKey: .fileName)
    case .remote(let url):
      try container.encode("remote", forKey: .type)
      try container.encode(url, forKey: .url)
    case .placeholder:
      try container.encode("placeholder", forKey: .type)
    }
  }
}
