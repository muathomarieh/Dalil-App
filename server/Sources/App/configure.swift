import Fluent
import FluentPostgresDriver
import JWT
import Vapor

public func configure(_ app: Application) async throws {
    let config = try AppConfig.load(for: app.environment, workingDirectory: app.directory.workingDirectory)
    app.config = config

    // Middleware: our error middleware replaces Vapor's default and must run first.
    app.middleware = .init()
    app.middleware.use(RouteLoggingMiddleware(logLevel: .info))
    app.middleware.use(APIErrorMiddleware(environment: app.environment))

    // JSON: ISO-8601 dates per API.md §0.
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    ContentConfiguration.global.use(encoder: encoder, for: .json)
    ContentConfiguration.global.use(decoder: decoder, for: .json)

    // Database
    // TLS is controlled by the URL, e.g. `?tlsmode=require` (default `prefer`).
    let postgres = try SQLPostgresConfiguration(url: config.databaseURL)
    app.databases.use(.postgres(configuration: postgres), as: .psql)

    // Auth
    app.passwords.use(.bcrypt(cost: config.bcryptCost))
    await app.jwt.keys.add(hmac: HMACKey(from: config.jwtSecret), digestAlgorithm: .sha256)
    app.jwt.apple.applicationIdentifier = config.appleBundleID
    app.jwt.google.applicationIdentifier = config.googleClientID

    // Storage
    switch config.storageDriver {
    case .local:
        let local = LocalObjectStorage(config: config)
        try FileManager.default.createDirectory(atPath: local.mediaDirectory, withIntermediateDirectories: true)
        // Serves `<root>/media/<key>` at `/media/<key>`.
        app.middleware.use(FileMiddleware(publicDirectory: local.rootDirectory + "/"))
        app.objectStorage = local
    case .s3:
        guard let s3 = config.s3 else { throw ConfigError.missing(["S3_*"]) }
        app.objectStorage = S3ObjectStorage(config: s3, mediaBaseURL: config.mediaBaseURL, ttl: config.uploadURLTTL)
    }

    for feature in Features.all {
        app.migrations.add(feature.migrations)
    }

    app.asyncCommands.use(SeedCommand(), as: "seed")

    try routes(app)
}
