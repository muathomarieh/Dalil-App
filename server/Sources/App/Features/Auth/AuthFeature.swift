import Fluent
import Vapor

struct AuthFeature: FeatureModule {
    var migrations: [any Migration] { [CreateAuthIdentities(), CreateRefreshTokens(), AddUserEmailVerifiedAt()] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes
            .grouped(RateLimitMiddleware(bucket: "auth", limiter: app.rateLimiter))
            .register(collection: AuthController())
    }
}
