import Fluent
import Vapor

struct AchievementsController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.get("achievements", use: list)
        routes.grouped(AuthGuard()).get("me", "achievements", use: mine)
    }

    @Sendable
    func list(req: Request) async throws -> [AchievementDTO] {
        try await Achievement.query(on: req.db)
            .sort(\.$xpReward, .ascending)
            .sort(\.$title, .ascending)
            .all()
            .map(AchievementDTO.init)
    }

    @Sendable
    func mine(req: Request) async throws -> [AchievementDTO] {
        try await UserAchievements.achievements(of: req.principal.userID, on: req.db).map(AchievementDTO.init)
    }
}
