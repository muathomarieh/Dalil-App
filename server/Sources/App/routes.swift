import Vapor

func routes(_ app: Application) throws {
    app.get("health") { _ in ["status": "ok"] }

    let v1 = app.grouped("v1")
    for feature in Features.all {
        try feature.boot(app: app, routes: v1)
    }
}
