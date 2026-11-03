import Vapor

struct GeoLocationDTO: Content {
    let latitude: Double
    let longitude: Double
    let address: String
    let city: String
}

/// API.md §3 `Place`.
struct PlaceDTO: Content {
    let id: String
    let name: String
    let subtitle: String
    let description: String
    let location: GeoLocationDTO
    let category: PlaceCategory
    let images: [String]
    let rating: Double
    let reviewCount: Int
    let keyFacts: [String]
    let openingHours: OpeningHours
    let pricing: Int
    let accessibility: Bool
    let createdAt: Date
    let updatedAt: Date

    init(_ place: Place) throws {
        let createdAt = place.createdAt ?? Date()
        self.id = try place.requireID().wire
        self.name = place.name
        self.subtitle = place.subtitle
        self.description = place.placeDescription
        self.location = GeoLocationDTO(
            latitude: place.latitude, longitude: place.longitude, address: place.address, city: place.city
        )
        self.category = place.category
        self.images = place.images
        self.rating = place.rating
        self.reviewCount = place.reviewCount
        self.keyFacts = place.keyFacts
        self.openingHours = place.openingHours
        self.pricing = place.pricing
        self.accessibility = place.accessibility
        self.createdAt = createdAt
        self.updatedAt = place.updatedAt ?? createdAt
    }
}

/// Flat wire form agreed with the iOS client:
/// `{ "type": "bundled" | "remote" | "placeholder", "fileName": String?, "url": String? }`.
enum ARModelSourceDTO: Codable, Sendable, Equatable {
    case bundled(fileName: String)
    case remote(url: String)
    case placeholder

    init(kind: ARModelKind, reference: String?) {
        switch (kind, reference) {
        case (.bundled, let name?): self = .bundled(fileName: name)
        case (.remote, let url?): self = .remote(url: url)
        default: self = .placeholder
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, fileName, url
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(ARModelKind.self, forKey: .type) {
        case .bundled: self = .bundled(fileName: try container.decode(String.self, forKey: .fileName))
        case .remote: self = .remote(url: try container.decode(String.self, forKey: .url))
        case .placeholder: self = .placeholder
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .bundled(let fileName):
            try container.encode(ARModelKind.bundled, forKey: .type)
            try container.encode(fileName, forKey: .fileName)
            try container.encodeNil(forKey: .url)
        case .remote(let url):
            try container.encode(ARModelKind.remote, forKey: .type)
            try container.encodeNil(forKey: .fileName)
            try container.encode(url, forKey: .url)
        case .placeholder:
            try container.encode(ARModelKind.placeholder, forKey: .type)
            try container.encodeNil(forKey: .fileName)
            try container.encodeNil(forKey: .url)
        }
    }
}

/// API.md §3 `ARExperience` (mirrors `Dalil/Models/ARExperience.swift`).
struct ARExperienceDTO: Content {
    let id: String
    let placeId: String
    let title: String
    let subtitle: String
    let modelSource: ARModelSourceDTO
    let initialSize: Double

    init(_ experience: ARExperience) throws {
        self.id = try experience.requireID().wire
        self.placeId = experience.$place.id.wire
        self.title = experience.title
        self.subtitle = experience.subtitle
        self.modelSource = ARModelSourceDTO(kind: experience.modelKind, reference: experience.modelReference)
        self.initialSize = experience.initialSize
    }
}
