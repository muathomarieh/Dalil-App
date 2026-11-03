import Fluent
import SQLKit

/// Full-text search over posts (`GET /posts?q=`) and the index behind `sort=trending`.
///
/// Like places, the vector uses the `simple` configuration (no stemming; content mixes English and
/// Arabic transliterations) and queries are prefix matches. Hashtags are stored without `#`
/// (`PostInput.hashtags`), so `#petra` and `petra` find the same posts.
/// `array_to_string` is only STABLE, which generated columns reject, hence the IMMUTABLE wrapper.
struct AddPostsSearch: AsyncMigration {
    var name: String { "2026_11_04_0500_AddPostsSearch" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            """
            CREATE FUNCTION dalil_hashtags_text(tags text[]) RETURNS text
            LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT coalesce(array_to_string(tags, ' '), '') $$
            """,
            """
            ALTER TABLE posts ADD COLUMN search_vector tsvector GENERATED ALWAYS AS (
                setweight(to_tsvector('simple', coalesce(title, '')), 'A') ||
                setweight(to_tsvector('simple', dalil_hashtags_text(hashtags)), 'A') ||
                setweight(to_tsvector('simple', coalesce(text, '')), 'B')
            ) STORED
            """,
            "CREATE INDEX posts_search_idx ON posts USING GIN (search_vector)",
            // `sort=trending` counts each post's likes inside a time window.
            "CREATE INDEX post_likes_post_created_idx ON post_likes (post_id, created_at)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute([
            "DROP INDEX IF EXISTS post_likes_post_created_idx",
            "DROP INDEX IF EXISTS posts_search_idx",
            "ALTER TABLE posts DROP COLUMN IF EXISTS search_vector",
            "DROP FUNCTION IF EXISTS dalil_hashtags_text(text[])",
        ])
    }
}
