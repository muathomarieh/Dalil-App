import Fluent
import Vapor

struct PlacesFeature: FeatureModule {
    var migrations: [any Migration] { [CreatePlaces(), AddPlacesSearch(), CreateARExperiences()] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes.register(collection: PlacesController())
    }
}
