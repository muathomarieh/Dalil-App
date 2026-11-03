import Fluent
import Vapor

struct UsersController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let me = routes.grouped("me")
        me.get(use: show)
        me.patch(use: update)
        me.delete(use: delete)

        routes.get("users", ":userID", use: summary)
    }

    @Sendable
    func show(req: Request) async throws -> UserDTO {
        try UserDTO(try await req.currentUser())
    }

    @Sendable
    func update(req: Request) async throws -> UserDTO {
        try UpdateMeRequest.validate(content: req)
        let patch = try req.content.decode(UpdateMeRequest.self)
        let user = try await req.currentUser()

        if let displayName = patch.displayName {
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw APIError.validation("displayName must not be empty.") }
            user.displayName = trimmed
        }
        if let bio = patch.bio { user.bio = bio }
        if let avatarURL = patch.avatarURL {
            if avatarURL.isEmpty {
                user.avatarURL = nil
            } else {
                try MediaURLPolicy(config: req.config).validate(avatarURL, field: "avatarURL")
                user.avatarURL = avatarURL
            }
        }
        if let settings = patch.settings {
            user.settings = settings.applied(to: user.settings)
        }
        try await user.save(on: req.db)
        return try UserDTO(user)
    }

    /// Deletes the account: settles and redacts its orders, then removes the user row; owned rows
    /// (identities, refresh tokens, posts, likes, achievements, cart, seller profile) cascade.
    /// See `AccountDeletion`.
    @Sendable
    func delete(req: Request) async throws -> HTTPStatus {
        let user = try await req.currentUser()
        try await AccountDeletion(db: req.db, provider: req.application.paymentProvider, logger: req.logger)
            .delete(userID: try user.requireID())
        return .noContent
    }

    @Sendable
    func summary(req: Request) async throws -> UserSummaryDTO {
        guard let id = req.parameters.get("userID", as: UUID.self),
              let user = try await User.find(id, on: req.db)
        else {
            throw APIError.notFound("User not found.")
        }
        return try UserSummaryDTO(user)
    }
}
