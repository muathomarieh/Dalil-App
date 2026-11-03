import Fluent
import Vapor

struct UploadsFeature: FeatureModule {
    var migrations: [any Migration] { [] }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        try routes.register(collection: UploadsController(
            storage: app.objectStorage,
            local: app.objectStorage as? LocalObjectStorage
        ))
    }
}
