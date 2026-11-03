import Fluent
import Vapor

struct UsersFeature: FeatureModule {
    var migrations: [any Migration] { [CreateUsers()] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes.grouped(AuthGuard()).register(collection: UsersController())
    }
}
