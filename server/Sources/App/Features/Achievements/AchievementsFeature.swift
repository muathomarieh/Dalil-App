import Fluent
import Vapor

struct AchievementsFeature: FeatureModule {
    var migrations: [any Migration] { [CreateAchievements(), CreateUserAchievements()] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes.register(collection: AchievementsController())
    }
}
