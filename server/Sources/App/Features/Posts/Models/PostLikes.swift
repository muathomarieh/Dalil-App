import Fluent
import SQLKit
import Vapor

/// `post_likes (user_id, post_id)` join table with a composite primary key.
/// `posts.likes_count` is kept in sync by a database trigger, so every operation here is a
/// single idempotent statement and concurrent likes can never lose updates.
enum PostLikes {
    static let table = "post_likes"

    struct State: Content {
        let likesCount: Int
        let likedByMe: Bool
    }

    static func like(postID: UUID, userID: UUID, on db: any Database) async throws -> State {
        try await db.sql.raw("""
            INSERT INTO post_likes (user_id, post_id, created_at)
            SELECT \(bind: userID), \(bind: postID), now()
            WHERE EXISTS (SELECT 1 FROM posts WHERE id = \(bind: postID))
            ON CONFLICT DO NOTHING
            """).run()
        return State(likesCount: try await count(postID: postID, on: db), likedByMe: true)
    }

    static func unlike(postID: UUID, userID: UUID, on db: any Database) async throws -> State {
        try await db.sql.raw("""
            DELETE FROM post_likes WHERE user_id = \(bind: userID) AND post_id = \(bind: postID)
            """).run()
        return State(likesCount: try await count(postID: postID, on: db), likedByMe: false)
    }

    /// The subset of `postIDs` the user has liked — one query per page, no N+1.
    static func likedPostIDs(among postIDs: [UUID], userID: UUID, on db: any Database) async throws -> Set<UUID> {
        guard !postIDs.isEmpty else { return [] }
        let rows = try await db.sql.select()
            .column("post_id")
            .from(table)
            .where("user_id", .equal, userID)
            .where("post_id", .in, postIDs)
            .all()
        return Set(try rows.map { try $0.decode(column: "post_id", as: UUID.self) })
    }

    private static func count(postID: UUID, on db: any Database) async throws -> Int {
        guard let post = try await Post.find(postID, on: db) else {
            throw APIError.notFound("Post not found.")
        }
        return post.likesCount
    }
}
