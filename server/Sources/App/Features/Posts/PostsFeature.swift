import Fluent
import Vapor

struct PostsFeature: FeatureModule {
    var migrations: [any Migration] { [CreatePosts(), CreatePostLikes()] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes.register(collection: PostsController())
    }
}
