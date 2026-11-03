import Fluent
import FluentSQL
import Vapor

/// `sort=` values of `GET /posts`.
enum PostSort: String, CaseIterable, Sendable {
    /// `(created_at desc, id desc)` — the default feed.
    case newest
    /// Likes received in the last 7 days, then newest first.
    case trending

    static let trendingWindow: TimeInterval = 7 * 24 * 60 * 60
}

/// Opaque cursor for `sort=trending`, base64url JSON.
///
/// The like-count window (`w0`…`w1`) is fixed when the first page is served and carried in the
/// cursor, so likes arriving while the user scrolls never reorder rows between pages (no skips, no
/// repeats). Keys differ from `PageCursor` (`k` instead of `t`), so a cursor issued for one sort
/// never decodes as the other.
struct TrendingCursor: Codable, Sendable, Equatable {
    let s: String
    /// Likes of the last row inside the window.
    let n: Int
    /// `created_at` of the last row, microseconds since 1970.
    let k: Int64
    let id: UUID
    /// Window start / end, microseconds since 1970.
    let w0: Int64
    let w1: Int64

    init(score: Int, createdAt: Date, id: UUID, window: TrendingWindow) {
        self.s = PostSort.trending.rawValue
        self.n = score
        self.k = Self.micros(createdAt)
        self.id = id
        self.w0 = Self.micros(window.from)
        self.w1 = Self.micros(window.to)
    }

    init(encoded: String) throws {
        guard let data = Data(base64URLEncoded: encoded),
              let cursor = try? JSONDecoder().decode(TrendingCursor.self, from: data),
              cursor.s == PostSort.trending.rawValue
        else {
            throw APIError.badRequest("Invalid cursor.")
        }
        self = cursor
    }

    func encoded() -> String {
        ((try? JSONEncoder().encode(self)) ?? Data()).base64URLEncodedString()
    }

    var createdAt: Date { Self.date(k) }
    var window: TrendingWindow { TrendingWindow(from: Self.date(w0), to: Self.date(w1)) }

    private static func micros(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1_000_000).rounded()) }
    private static func date(_ micros: Int64) -> Date { Date(timeIntervalSince1970: Double(micros) / 1_000_000) }
}

/// `(from, to]` — the likes that count towards trending.
struct TrendingWindow: Sendable, Equatable {
    let from: Date
    let to: Date

    static func endingNow() -> TrendingWindow {
        let now = Date()
        return TrendingWindow(from: now.addingTimeInterval(-PostSort.trendingWindow), to: now)
    }

    /// Likes of `posts.id` inside the window (correlated subquery, served by `post_likes_post_created_idx`).
    var scoreExpression: SQLQueryString {
        """
        (SELECT count(*) FROM post_likes l
         WHERE l.post_id = posts.id AND l.created_at > \(bind: from) AND l.created_at <= \(bind: to))
        """
    }
}

extension QueryBuilder where Model == Post {
    /// One page in trending order: `(likes in window desc, created_at desc, id desc)`.
    func paginateTrending(limit: Int, cursor rawCursor: String?, on db: any Database) async throws -> (items: [Post], nextCursor: String?) {
        let cursor = try rawCursor.flatMap { $0.isEmpty ? nil : try TrendingCursor(encoded: $0) }
        let window = cursor?.window ?? .endingNow()
        let score = window.scoreExpression

        if let cursor {
            filter(.sql(embed: """
                (\(score), posts.created_at, posts.id) < (
                    \(bind: cursor.n),
                    COALESCE((SELECT c.created_at FROM posts c WHERE c.id = \(bind: cursor.id)), \(bind: cursor.createdAt)),
                    \(bind: cursor.id)
                )
                """))
        }
        let pageSize = PageRequest(limit: limit, cursor: nil).limit
        let rows = try await self
            .sort(.sql(embed: "\(score) DESC"))
            .sort("created_at", .descending)
            .sort("id", .descending)
            .limit(pageSize + 1)
            .all()

        let items = Array(rows.prefix(pageSize))
        guard rows.count > pageSize, let last = items.last, let id = last.id, let createdAt = last.createdAt else {
            return (items, nil)
        }
        let scores = try await PostFeed.likeCounts(postIDs: [id], in: window, on: db)
        return (items, TrendingCursor(score: scores[id] ?? 0, createdAt: createdAt, id: id, window: window).encoded())
    }
}

enum PostFeed {
    /// Likes per post inside `window` (posts without likes are absent).
    static func likeCounts(postIDs: [UUID], in window: TrendingWindow, on db: any Database) async throws -> [UUID: Int] {
        guard !postIDs.isEmpty else { return [:] }
        let rows = try await db.sql.raw("""
            SELECT post_id, count(*)::int AS n FROM post_likes
            WHERE post_id IN (\(binds: postIDs)) AND created_at > \(bind: window.from) AND created_at <= \(bind: window.to)
            GROUP BY post_id
            """).all()
        var counts: [UUID: Int] = [:]
        for row in rows {
            counts[try row.decode(column: "post_id", as: UUID.self)] = try row.decode(column: "n", as: Int.self)
        }
        return counts
    }
}
