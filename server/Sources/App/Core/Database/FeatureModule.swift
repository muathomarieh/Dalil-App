import Fluent
import Vapor

/// A vertical slice of the API (Auth, Users, Places, …).
///
/// Each feature contributes its migrations (in dependency order) and its routes.
/// Adding a feature — e.g. `StoreFeature` for API.md §7 — means one new conformance
/// appended to `Features.all`; nothing else in `configure.swift` changes.
protocol FeatureModule: Sendable {
    var migrations: [any Migration] { get }
    func boot(app: Application, routes: any RoutesBuilder) throws
}

enum Features {
    /// Order matters for migrations: referenced tables first.
    static let all: [any FeatureModule] = [
        UsersFeature(),
        AuthFeature(),
        PlacesFeature(),
        AchievementsFeature(),
        PostsFeature(),
        UploadsFeature(),
        // StoreFeature() — API.md §7, next phase.
    ]
}
