import Fluent
import FluentSQL
import Vapor

struct PostsController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let posts = routes.grouped("posts")

        let readable = posts.grouped(OptionalAuthentication())
        readable.get(use: list)
        readable.get(":postID", use: show)

        let writable = posts.grouped(AuthGuard())
        writable.post(use: create)
        writable.patch(":postID", use: update)
        writable.delete(":postID", use: delete)
        writable.put(":postID", "like", use: like)
        writable.delete(":postID", "like", use: unlike)
    }

    /// `?category&placeId&authorId&q&sort=newest|trending&limit&cursor`. `q` is a prefix full-text
    /// match over title, hashtags and text; it combines with every filter and both sorts.
    @Sendable
    func list(req: Request) async throws -> Page<PostDTO> {
        let sortRaw = req.query[String.self, at: "sort"]?.trimmingCharacters(in: .whitespaces).nonEmpty ?? PostSort.newest.rawValue
        guard let sort = PostSort(rawValue: sortRaw) else {
            throw APIError.badRequest("sort must be one of \(PostSort.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        let query = Post.query(on: req.db).with(\.$author).with(\.$place)

        if let raw = req.query[String.self, at: "category"], !raw.isEmpty {
            guard let category = PostCategory(rawValue: raw) else {
                throw APIError.badRequest("Unknown category '\(raw)'.")
            }
            query.filter(\.$category == category)
        }
        if let placeID = try uuidQuery(req, "placeId") {
            query.filter(\.$place.$id == placeID)
        }
        if let authorID = try uuidQuery(req, "authorId") {
            query.filter(\.$author.$id == authorID)
        }
        if let q = req.query[String.self, at: "q"], let tsquery = PlaceSearchQuery.tsquery(from: q) {
            query.filter(.sql(embed: "\(ident: Post.schema).\(ident: "search_vector") @@ to_tsquery('simple', \(bind: tsquery))"))
        }

        let result: (items: [Post], nextCursor: String?)
        switch sort {
        case .newest:
            result = try await query.paginate(try req.pageRequest())
        case .trending:
            let limit = (try? req.query.get(Int.self, at: "limit")) ?? 20
            result = try await query.paginateTrending(limit: limit, cursor: req.query[String.self, at: "cursor"], on: req.db)
        }
        return Page(items: try await render(result.items, req: req), nextCursor: result.nextCursor)
    }

    @Sendable
    func show(req: Request) async throws -> PostDTO {
        let post = try await findPost(req, eagerLoad: true)
        return try await render([post], req: req)[0]
    }

    @Sendable
    func create(req: Request) async throws -> Response {
        try CreatePostRequest.validate(content: req)
        let body = try req.content.decode(CreatePostRequest.self)
        let userID = try req.principal.userID

        let text = body.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let imageURLs = body.imageURLs ?? []
        guard !text.isEmpty || !imageURLs.isEmpty else {
            throw APIError.validation("A post needs text or at least one image.")
        }
        let mediaPolicy = MediaURLPolicy(config: req.config)
        for url in imageURLs { try mediaPolicy.validate(url, field: "imageURLs") }

        if let placeID = body.placeId, try await Place.find(placeID, on: req.db) == nil {
            throw APIError.validation("placeId does not reference an existing place.")
        }

        let post = Post(
            authorID: userID,
            title: PostInput.optionalText(body.title),
            text: text,
            hashtags: try PostInput.hashtags(body.hashtags ?? []),
            category: body.category,
            placeID: body.placeId,
            location: PostInput.optionalText(body.location),
            imageURLs: imageURLs
        )
        try await post.create(on: req.db)

        let created = try await reload(post, req: req)
        return try await created.encodeResponse(status: .created, for: req)
    }

    @Sendable
    func update(req: Request) async throws -> PostDTO {
        try UpdatePostRequest.validate(content: req)
        let body = try req.content.decode(UpdatePostRequest.self)
        let post = try await findOwnedPost(req)

        if body.title != nil { post.title = PostInput.optionalText(body.title) }
        if let text = body.text {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty || !post.imageURLs.isEmpty else {
                throw APIError.validation("A post needs text or at least one image.")
            }
            post.text = trimmed
        }
        if let hashtags = body.hashtags { post.hashtags = try PostInput.hashtags(hashtags) }
        if let category = body.category { post.category = category }
        if body.location != nil { post.location = PostInput.optionalText(body.location) }
        try await post.save(on: req.db)

        return try await reload(post, req: req)
    }

    @Sendable
    func delete(req: Request) async throws -> HTTPStatus {
        try await findOwnedPost(req).delete(on: req.db)
        return .noContent
    }

    @Sendable
    func like(req: Request) async throws -> PostLikes.State {
        try await PostLikes.like(postID: try postID(req), userID: try req.principal.userID, on: req.db)
    }

    @Sendable
    func unlike(req: Request) async throws -> PostLikes.State {
        try await PostLikes.unlike(postID: try postID(req), userID: try req.principal.userID, on: req.db)
    }

    // MARK: - Helpers

    private func render(_ posts: [Post], req: Request) async throws -> [PostDTO] {
        var liked: Set<UUID> = []
        if let principal = req.auth.get(AuthPrincipal.self) {
            liked = try await PostLikes.likedPostIDs(among: posts.compactMap(\.id), userID: principal.userID, on: req.db)
        }
        return try posts.map { post in
            try PostDTO(post, likedByMe: post.id.map(liked.contains) ?? false)
        }
    }

    private func reload(_ post: Post, req: Request) async throws -> PostDTO {
        guard let fresh = try await Post.query(on: req.db)
            .filter(\.$id == post.requireID())
            .with(\.$author)
            .with(\.$place)
            .first()
        else {
            throw APIError.notFound("Post not found.")
        }
        return try await render([fresh], req: req)[0]
    }

    private func postID(_ req: Request) throws -> UUID {
        guard let id = req.parameters.get("postID", as: UUID.self) else {
            throw APIError.notFound("Post not found.")
        }
        return id
    }

    private func findPost(_ req: Request, eagerLoad: Bool) async throws -> Post {
        let query = Post.query(on: req.db).filter(\.$id == (try postID(req)))
        if eagerLoad { query.with(\.$author).with(\.$place) }
        guard let post = try await query.first() else {
            throw APIError.notFound("Post not found.")
        }
        return post
    }

    private func findOwnedPost(_ req: Request) async throws -> Post {
        let post = try await findPost(req, eagerLoad: false)
        guard post.$author.id == (try req.principal.userID) else {
            throw APIError.forbidden("Only the author can modify this post.")
        }
        return post
    }

    private func uuidQuery(_ req: Request, _ key: String) throws -> UUID? {
        guard let raw = req.query[String.self, at: key], !raw.isEmpty else { return nil }
        guard let id = UUID(uuidString: raw) else {
            throw APIError.badRequest("\(key) must be a UUID.")
        }
        return id
    }
}
