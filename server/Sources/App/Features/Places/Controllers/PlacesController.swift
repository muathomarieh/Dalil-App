import Fluent
import FluentSQL
import Vapor

struct PlacesController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let places = routes.grouped("places")
        places.get(use: list)
        places.get("trending", use: trending)
        places.get(":placeID", use: show)
        places.get(":placeID", "ar-experience", use: arExperience)
    }

    @Sendable
    func list(req: Request) async throws -> Page<PlaceDTO> {
        let page = try req.pageRequest()
        let query = Place.query(on: req.db)

        if let raw = req.query[String.self, at: "category"], !raw.isEmpty {
            guard let category = PlaceCategory(rawValue: raw) else {
                throw APIError.badRequest("Unknown category '\(raw)'.")
            }
            query.filter(\.$category == category)
        }
        if let q = req.query[String.self, at: "q"], let tsquery = PlaceSearchQuery.tsquery(from: q) {
            query.filter(.sql(embed: "\(ident: Place.schema).\(ident: "search_vector") @@ to_tsquery('simple', \(bind: tsquery))"))
        }

        let result = try await query.paginate(page)
        return Page(items: try result.items.map(PlaceDTO.init), nextCursor: result.nextCursor)
    }

    @Sendable
    func trending(req: Request) async throws -> [PlaceDTO] {
        let limit = min(max((try? req.query.get(Int.self, at: "limit")) ?? 10, 1), PageRequest.maxLimit)
        return try await Place.query(on: req.db)
            .sort(.sql(unsafeRaw: "(rating * review_count) DESC"))
            .sort(\.$id, .descending)
            .limit(limit)
            .all()
            .map(PlaceDTO.init)
    }

    @Sendable
    func show(req: Request) async throws -> PlaceDTO {
        try PlaceDTO(try await findPlace(req))
    }

    @Sendable
    func arExperience(req: Request) async throws -> ARExperienceDTO {
        let place = try await findPlace(req)
        guard let experience = try await ARExperience.query(on: req.db)
            .filter(\.$place.$id == place.requireID())
            .first()
        else {
            throw APIError.notFound("This place has no AR experience.")
        }
        return try ARExperienceDTO(experience)
    }

    private func findPlace(_ req: Request) async throws -> Place {
        guard let id = req.parameters.get("placeID", as: UUID.self),
              let place = try await Place.find(id, on: req.db)
        else {
            throw APIError.notFound("Place not found.")
        }
        return place
    }
}
