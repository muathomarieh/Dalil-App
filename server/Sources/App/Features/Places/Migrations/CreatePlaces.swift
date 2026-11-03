import Fluent
import SQLKit

struct CreatePlaces: AsyncMigration {
    var name: String { "2026_11_03_0300_CreatePlaces" }

    func prepare(on database: any Database) async throws {
        var builder = database.enum("place_category")
        for category in PlaceCategory.allCases { builder = builder.case(category.rawValue) }
        let category = try await builder.create()

        try await database.schema(Place.schema)
            .id()
            .field("slug", .string, .required)
            .field("name", .string, .required)
            .field("subtitle", .string, .required)
            .field("description", .string, .required)
            .field("latitude", .double, .required)
            .field("longitude", .double, .required)
            .field("address", .string, .required)
            .field("city", .string, .required)
            .field("category", category, .required)
            .field("images", .array(of: .string), .required)
            .field("rating", .double, .required, .sql(.default(0)))
            .field("review_count", .int, .required, .sql(.default(0)))
            .field("key_facts", .array(of: .string), .required)
            .field("opening_hours", .dictionary, .required)
            .field("pricing", .int, .required, .sql(.default(0)))
            .field("accessibility", .bool, .required, .sql(.default(false)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "slug", name: "places_slug_key")
            .create()

        try await database.execute([
            "CREATE INDEX places_created_at_id_idx ON places (created_at DESC, id DESC)",
            "CREATE INDEX places_category_idx ON places (category)",
            "CREATE INDEX places_trending_idx ON places ((rating * review_count) DESC)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Place.schema).delete()
        try await database.enum("place_category").delete()
    }
}

/// Full-text search over name, subtitle and description.
///
/// Uses the `simple` configuration (no stemming) because content mixes English and Arabic
/// transliterations; queries use prefix matching instead (see `PlaceSearchQuery`).
struct AddPlacesSearch: AsyncMigration {
    var name: String { "2026_11_03_0310_AddPlacesSearch" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            ALTER TABLE places ADD COLUMN search_vector tsvector GENERATED ALWAYS AS (
                setweight(to_tsvector('simple', coalesce(name, '')), 'A') ||
                setweight(to_tsvector('simple', coalesce(subtitle, '')), 'B') ||
                setweight(to_tsvector('simple', coalesce(description, '')), 'C')
            ) STORED
            """,
            "CREATE INDEX places_search_idx ON places USING GIN (search_vector)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute([
            "DROP INDEX IF EXISTS places_search_idx",
            "ALTER TABLE places DROP COLUMN IF EXISTS search_vector",
        ])
    }
}

struct CreateARExperiences: AsyncMigration {
    var name: String { "2026_11_03_0320_CreateARExperiences" }

    func prepare(on database: any Database) async throws {
        var builder = database.enum("ar_model_kind")
        for kind in ARModelKind.allCases { builder = builder.case(kind.rawValue) }
        let kind = try await builder.create()

        try await database.schema(ARExperience.schema)
            .id()
            .field("slug", .string, .required)
            .field("place_id", .uuid, .required, .references(Place.schema, "id", onDelete: .cascade))
            .field("title", .string, .required)
            .field("subtitle", .string, .required)
            .field("model_kind", kind, .required)
            .field("model_reference", .string)
            .field("initial_size", .double, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "slug", name: "ar_experiences_slug_key")
            // One experience per place, which also indexes the FK.
            .unique(on: "place_id", name: "ar_experiences_place_id_key")
            .constraint(.sql(embed: """
                CONSTRAINT \(ident: "ar_experiences_model_reference_check")
                CHECK ((model_kind = 'placeholder') = (model_reference IS NULL))
                """))
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(ARExperience.schema).delete()
        try await database.enum("ar_model_kind").delete()
    }
}
