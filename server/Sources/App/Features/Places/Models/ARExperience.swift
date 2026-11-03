import Fluent
import Vapor

/// Mirrors the iOS `ARModelSource` enum, stored as a kind plus an optional reference.
enum ARModelKind: String, Codable, CaseIterable, Sendable {
    case bundled
    case remote
    case placeholder
}

final class ARExperience: Model, @unchecked Sendable {
    static let schema = "ar_experiences"

    @ID(key: .id) var id: UUID?
    @Field(key: "slug") var slug: String
    @Parent(key: "place_id") var place: Place
    @Field(key: "title") var title: String
    @Field(key: "subtitle") var subtitle: String
    @Enum(key: "model_kind") var modelKind: ARModelKind
    /// Bundle file name (`bundled`) or absolute URL (`remote`); `nil` for `placeholder`.
    @OptionalField(key: "model_reference") var modelReference: String?
    /// Longest side of the model, in meters, when first placed on a surface.
    @Field(key: "initial_size") var initialSize: Double
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}
