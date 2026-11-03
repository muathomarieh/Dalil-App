import Fluent
import FluentSQL
import Vapor

/// `Page<T>` from API.md §0.
struct Page<Item: Content>: Content {
    let items: [Item]
    let nextCursor: String?
}

/// Helpers shared by every keyset cursor (`PageCursor`, `ProductCursor`, `TrendingCursor`).
///
/// Cursors carry the **values** of the last row's sort key and id, and the next page filters on
/// those values — never on the row as it is now — so edits (price, rating) or deletes between pages
/// can neither skip nor repeat rows.
enum Keyset {
    /// Microseconds since 1970 — Postgres' native timestamp precision. A `Date` decoded from
    /// Postgres converts back exactly (its error is far below half a microsecond).
    static func micros(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
    }

    static func date(_ micros: Int64) -> Date {
        Date(timeIntervalSince1970: Double(micros) / 1_000_000)
    }

    /// `micros` as an exact `timestamptz` SQL expression. Binding a `Date` would go through a
    /// truncating `Double` conversion (PostgresNIO) and can land one microsecond early.
    static func timestamp(_ micros: Int64) -> SQLQueryString {
        let (seconds, fraction) = micros.quotientAndRemainder(dividingBy: 1_000_000)
        let (wholeSeconds, micro) = fraction < 0 ? (seconds - 1, fraction + 1_000_000) : (seconds, fraction)
        var time = time_t(wholeSeconds)
        var parts = tm()
        gmtime_r(&time, &parts)
        let literal = String(
            format: "%04d-%02d-%02d %02d:%02d:%02d.%06lld+00",
            parts.tm_year + 1900, parts.tm_mon + 1, parts.tm_mday, parts.tm_hour, parts.tm_min, parts.tm_sec, micro
        )
        return "CAST(\(bind: literal) AS timestamptz)"
    }
}

/// Opaque keyset cursor over `(createdAt desc, id desc)`, encoded as base64url JSON.
struct PageCursor: Codable, Sendable, Equatable {
    /// `created_at` of the last row, microseconds since 1970.
    let t: Int64
    let id: UUID

    init(createdAt: Date, id: UUID) {
        self.t = Keyset.micros(createdAt)
        self.id = id
    }

    var createdAt: Date { Keyset.date(t) }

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
    /// Applies keyset pagination and returns one page. Filters on the cursor's encoded
    /// `(created_at, id)` values (exact to the microsecond, see `Keyset.timestamp`).
    func paginate(_ page: PageRequest) async throws -> (items: [Model], nextCursor: String?) {
        let table = SQLIdentifier(Model.schema)
        if let cursor = page.cursor {
            filter(.sql(embed: """
                (\(table).\(ident: "created_at"), \(table).\(ident: "id")) < (\(Keyset.timestamp(cursor.t)), \(bind: cursor.id))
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
