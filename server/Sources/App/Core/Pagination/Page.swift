import Fluent
import FluentSQL
import Vapor

/// `Page<T>` from API.md §0.
struct Page<Item: Content>: Content {
    let items: [Item]
    let nextCursor: String?
}

/// Opaque keyset cursor over `(createdAt desc, id desc)`, encoded as base64url JSON.
struct PageCursor: Codable, Sendable, Equatable {
    /// Microseconds since 1970 — Postgres' native timestamp precision.
    let t: Int64
    let id: UUID

    init(createdAt: Date, id: UUID) {
        self.t = Int64((createdAt.timeIntervalSince1970 * 1_000_000).rounded())
        self.id = id
    }

    var createdAt: Date { Date(timeIntervalSince1970: Double(t) / 1_000_000) }

    func encoded() -> String {
        let data = (try? JSONEncoder().encode(self)) ?? Data()
        return data.base64URLEncodedString()
    }

    init(encoded: String) throws {
        guard let data = Data(base64URLEncoded: encoded),
              let cursor = try? JSONDecoder().decode(PageCursor.self, from: data)
        else {
            throw APIError.badRequest("Invalid cursor.")
        }
        self = cursor
    }
}

struct PageRequest: Sendable {
    static let maxLimit = 50

    let limit: Int
    let cursor: PageCursor?

    init(limit: Int, cursor: PageCursor?) {
        self.limit = min(max(limit, 1), Self.maxLimit)
        self.cursor = cursor
    }
}

extension Request {
    /// Reads `?limit=&cursor=`. Out-of-range limits are clamped to `1...50`.
    func pageRequest(defaultLimit: Int = 20) throws -> PageRequest {
        let limit = (try? query.get(Int.self, at: "limit")) ?? defaultLimit
        let cursor = try (query[String.self, at: "cursor"]).flatMap { $0.isEmpty ? nil : try PageCursor(encoded: $0) }
        return PageRequest(limit: limit, cursor: cursor)
    }
}

/// Models listed with keyset pagination: UUID id plus a `created_at` timestamp column.
protocol KeysetPaginatable: Model where IDValue == UUID {
    var createdAt: Date? { get }
}

extension QueryBuilder where Model: KeysetPaginatable {
    /// Applies keyset pagination and returns one page.
    ///
    /// The cursor row's exact `created_at` is re-read from the database so the comparison never
    /// suffers from timestamp rounding; the encoded timestamp is only a fallback when the row
    /// has since been deleted.
    func paginate(_ page: PageRequest) async throws -> (items: [Model], nextCursor: String?) {
        let table = SQLIdentifier(Model.schema)
        if let cursor = page.cursor {
            filter(.sql(embed: """
                (\(table).\(ident: "created_at"), \(table).\(ident: "id")) < (
                    COALESCE((SELECT \(ident: "created_at") FROM \(table) WHERE \(ident: "id") = \(bind: cursor.id)), \(bind: cursor.createdAt)),
                    \(bind: cursor.id)
                )
                """))
        }
        let rows = try await sort("created_at", .descending)
            .sort("id", .descending)
            .limit(page.limit + 1)
            .all()

        let items = Array(rows.prefix(page.limit))
        guard rows.count > page.limit, let last = items.last, let id = last.id, let createdAt = last.createdAt else {
            return (items, nil)
        }
        return (items, PageCursor(createdAt: createdAt, id: id).encoded())
    }
}

extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(base64URLEncoded string: String) {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        self.init(base64Encoded: base64)
    }
}

extension UUID {
    /// API.md §0: IDs are lowercase UUID strings. `JSONEncoder` would emit uppercase.
    var wire: String { uuidString.lowercased() }
}
