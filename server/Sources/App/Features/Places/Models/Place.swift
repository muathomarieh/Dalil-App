import Fluent
import Vapor

enum PlaceCategory: String, Codable, CaseIterable, Sendable {
    case historical, cultural, natural, religious, entertainment, food, shopping
}

struct DaySchedule: Codable, Sendable, Equatable {
    let isOpen: Bool
    let openTime: String?
    let closeTime: String?
}

struct OpeningHours: Codable, Sendable, Equatable {
    let monday: DaySchedule
    let tuesday: DaySchedule
    let wednesday: DaySchedule
    let thursday: DaySchedule
    let friday: DaySchedule
    let saturday: DaySchedule
    let sunday: DaySchedule

    static func daily(_ schedule: DaySchedule) -> OpeningHours {
        OpeningHours(
            monday: schedule, tuesday: schedule, wednesday: schedule, thursday: schedule,
            friday: schedule, saturday: schedule, sunday: schedule
        )
    }
}

/// A point of interest. Admin-managed (seed / migrations) in v1.
///
/// The table also has a generated `search_vector tsvector` column (GIN-indexed) that the
/// model intentionally does not map; see `AddPlacesSearch`.
final class Place: Model, KeysetPaginatable, @unchecked Sendable {
    static let schema = "places"

    @ID(key: .id) var id: UUID?
    /// Stable human-readable key used by the seed (matches the iOS sample ids, e.g. `petra`).
    @Field(key: "slug") var slug: String
    @Field(key: "name") var name: String
    @Field(key: "subtitle") var subtitle: String
    @Field(key: "description") var placeDescription: String
    @Field(key: "latitude") var latitude: Double
    @Field(key: "longitude") var longitude: Double
    @Field(key: "address") var address: String
    @Field(key: "city") var city: String
    @Enum(key: "category") var category: PlaceCategory
    @Field(key: "images") var images: [String]
    @Field(key: "rating") var rating: Double
    @Field(key: "review_count") var reviewCount: Int
    @Field(key: "key_facts") var keyFacts: [String]
    @Field(key: "opening_hours") var openingHours: OpeningHours
    @Field(key: "pricing") var pricing: Int
    @Field(key: "accessibility") var accessibility: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}
