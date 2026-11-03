import Fluent
import SQLKit

struct CreatePosts: AsyncMigration {
    var name: String { "2026_11_03_0500_CreatePosts" }

    func prepare(on database: any Database) async throws {
        var builder = database.enum("post_category")
        for category in PostCategory.allCases { builder = builder.case(category.rawValue) }
        let category = try await builder.create()

        try await database.schema(Post.schema)
            .id()
            .field("author_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("title", .string)
            .field("text", .string, .required)
            .field("hashtags", .array(of: .string), .required)
            .field("category", category, .required)
            .field("place_id", .uuid, .references(Place.schema, "id", onDelete: .setNull))
            .field("location", .string)
            .field("image_urls", .array(of: .string), .required)
            .field("likes_count", .int, .required, .sql(.default(0)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .constraint(.sql(embed: "CONSTRAINT \(ident: "posts_likes_count_nonnegative") CHECK (likes_count >= 0)"))
            .create()

        try await database.execute([
            "CREATE INDEX posts_created_at_id_idx ON posts (created_at DESC, id DESC)",
            "CREATE INDEX posts_author_feed_idx ON posts (author_id, created_at DESC, id DESC)",
            "CREATE INDEX posts_place_feed_idx ON posts (place_id, created_at DESC, id DESC) WHERE place_id IS NOT NULL",
            "CREATE INDEX posts_category_feed_idx ON posts (category, created_at DESC, id DESC)",
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Post.schema).delete()
        try await database.enum("post_category").delete()
    }
}

struct CreatePostLikes: AsyncMigration {
    var name: String { "2026_11_03_0510_CreatePostLikes" }

    func prepare(on database: any Database) async throws {
        try await database.schema(PostLikes.table)
            .field("user_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("post_id", .uuid, .required, .references(Post.schema, "id", onDelete: .cascade))
            .field("created_at", .datetime, .required)
            .compositeIdentifier(over: "user_id", "post_id")
            .create()

        try await database.execute([
            "CREATE INDEX post_likes_post_id_idx ON post_likes (post_id)",
            """
            CREATE FUNCTION post_likes_maintain_count() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                IF TG_OP = 'INSERT' THEN
                    UPDATE posts SET likes_count = likes_count + 1 WHERE id = NEW.post_id;
                    RETURN NEW;
                ELSE
                    UPDATE posts SET likes_count = likes_count - 1 WHERE id = OLD.post_id;
                    RETURN OLD;
                END IF;
            END
            $$
            """,
            """
            CREATE TRIGGER post_likes_count AFTER INSERT OR DELETE ON post_likes
            FOR EACH ROW EXECUTE FUNCTION post_likes_maintain_count()
            """,
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.schema(PostLikes.table).delete()
        try await database.execute(["DROP FUNCTION IF EXISTS post_likes_maintain_count()"])
    }
}
