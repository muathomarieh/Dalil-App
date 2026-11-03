import Vapor

/// All runtime configuration, read once at boot from the environment.
///
/// In `production` every required value must be present; in other environments
/// sensible local-development defaults are used so `swift run` works out of the box.
struct AppConfig: Sendable {
    enum StorageDriver: String, Sendable {
        case local
        case s3
    }

    struct S3: Sendable {
        let endpoint: URL
        let bucket: String
        let region: String
        let accessKeyID: String
        let secretAccessKey: String
    }

    let databaseURL: String
    let jwtSecret: String
    let appleBundleID: String
    let googleClientID: String
    /// Externally reachable origin of this server, e.g. `https://api.dalil.app`.
    let publicBaseURL: String
    /// Prefix every stored image URL starts with, e.g. `https://media.dalil.app`.
    let mediaBaseURL: String
    let storageDriver: StorageDriver
    /// Filesystem root for the `local` storage driver. Files are written to `<root>/media/<key>`.
    let localStorageRoot: String
    let s3: S3?
    let bcryptCost: Int
    let accessTokenTTL: TimeInterval
    let refreshTokenTTL: TimeInterval
    let uploadURLTTL: TimeInterval

    // Store (API.md §7)
    /// `PAYMENT_PROVIDER` — `mock` in development, `disabled` by default in production (which refuses `mock`).
    let paymentProvider: String
    /// Shared secret used to verify payment webhooks (`PAYMENT_WEBHOOK_SECRET`).
    let paymentWebhookSecret: String
    /// Numeric App Store app id (`APPLE_APP_APPLE_ID`); required to accept Production transactions.
    let appleAppAppleID: Int64?
    /// Accept StoreKit transactions from Xcode's local `.storekit` testing, which Apple does not sign.
    /// Development only; production refuses it.
    let appleAllowXcodeTransactions: Bool
    /// OCSP revocation checks against Apple when verifying StoreKit JWS (production).
    let appleOnlineChecks: Bool
    /// Unpaid orders older than this are cancelled and their stock restored (`ORDER_PAYMENT_TIMEOUT_MINUTES`).
    let orderPaymentTimeout: TimeInterval
    /// How often the expiry sweep runs (`ORDER_EXPIRY_INTERVAL_SECONDS`); `0` disables it.
    let orderExpiryInterval: TimeInterval

    static func load(for environment: Environment, workingDirectory: String) throws -> AppConfig {
        var reader = EnvironmentReader(isProduction: environment == .production)

        let defaultDatabase: String = {
            let user = Environment.get("USER") ?? "postgres"
            let name = environment == .testing ? "dalil_test" : "dalil_dev"
            return "postgres://\(user)@localhost:5432/\(name)"
        }()
        let databaseURL = environment == .testing
            ? reader.optional("DATABASE_URL_TEST") ?? defaultDatabase
            : reader.required("DATABASE_URL", devDefault: defaultDatabase)

        let jwtSecret = reader.required("JWT_SECRET", devDefault: "dev-only-insecure-jwt-secret-change-me-0123456789")
        let appleBundleID = reader.required("APPLE_BUNDLE_ID", devDefault: "com.eightbitbiss.Dalil")
        let googleClientID = reader.required("GOOGLE_CLIENT_ID", devDefault: "364982276746-955om5tv9g3nghejjbgku45rj6vinoe3.apps.googleusercontent.com")
        let publicBaseURL = reader.required("PUBLIC_BASE_URL", devDefault: "http://localhost:8080").trimmingSuffix("/")

        let driverRaw = reader.optional("STORAGE_DRIVER") ?? "local"
        guard let storageDriver = StorageDriver(rawValue: driverRaw) else {
            throw ConfigError.invalid("STORAGE_DRIVER", "must be 'local' or 's3', got '\(driverRaw)'")
        }
        let mediaBaseURL = (storageDriver == .s3
            ? reader.required("MEDIA_BASE_URL", devDefault: "\(publicBaseURL)/media")
            : reader.optional("MEDIA_BASE_URL") ?? "\(publicBaseURL)/media").trimmingSuffix("/")

        let defaultStorageRoot = environment == .testing
            ? "\(workingDirectory)Storage/test"
            : "\(workingDirectory)Storage"
        let localStorageRoot = reader.optional("LOCAL_STORAGE_PATH") ?? defaultStorageRoot

        var s3: S3?
        if storageDriver == .s3 {
            let endpointRaw = reader.requiredAlways("S3_ENDPOINT")
            s3 = S3(
                endpoint: URL(string: endpointRaw) ?? URL(fileURLWithPath: "/"),
                bucket: reader.requiredAlways("S3_BUCKET"),
                region: reader.optional("S3_REGION") ?? "auto",
                accessKeyID: reader.requiredAlways("S3_ACCESS_KEY_ID"),
                secretAccessKey: reader.requiredAlways("S3_SECRET_ACCESS_KEY")
            )
            if URL(string: endpointRaw)?.host == nil {
                throw ConfigError.invalid("S3_ENDPOINT", "must be an absolute URL")
            }
        }

        let bcryptCost = Int(reader.optional("BCRYPT_COST") ?? "") ?? (environment == .testing ? 4 : 12)

        // Production defaults to `disabled` (no real gateway yet): the server boots, checkout answers 503.
        let paymentProvider = (reader.optional("PAYMENT_PROVIDER") ?? (environment == .production ? "disabled" : "mock")).lowercased()
        let paymentWebhookSecret = paymentProvider == "disabled"
            ? reader.optional("PAYMENT_WEBHOOK_SECRET") ?? ""
            : reader.required("PAYMENT_WEBHOOK_SECRET", devDefault: "dev-only-payment-webhook-secret")
        let appleAppAppleIDRaw = environment == .production
            ? reader.requiredAlways("APPLE_APP_APPLE_ID")
            : reader.optional("APPLE_APP_APPLE_ID") ?? ""
        var appleAppAppleID: Int64?
        if !appleAppAppleIDRaw.isEmpty {
            guard let parsed = Int64(appleAppAppleIDRaw), parsed > 0 else {
                throw ConfigError.invalid("APPLE_APP_APPLE_ID", "must be the numeric App Store app id")
            }
            appleAppAppleID = parsed
        }
        let allowXcodeRaw = reader.optional("APPLE_ALLOW_XCODE_TRANSACTIONS")
        let appleAllowXcodeTransactions = allowXcodeRaw.map { ["1", "true", "yes"].contains($0.lowercased()) }
            ?? (environment == .development)

        let timeoutRaw = reader.optional("ORDER_PAYMENT_TIMEOUT_MINUTES") ?? "30"
        guard let timeoutMinutes = Int(timeoutRaw), timeoutMinutes > 0 else {
            throw ConfigError.invalid("ORDER_PAYMENT_TIMEOUT_MINUTES", "must be a positive number of minutes")
        }
        let intervalRaw = reader.optional("ORDER_EXPIRY_INTERVAL_SECONDS") ?? (environment == .testing ? "0" : "60")
        guard let intervalSeconds = Int(intervalRaw), intervalSeconds >= 0 else {
            throw ConfigError.invalid("ORDER_EXPIRY_INTERVAL_SECONDS", "must be 0 (off) or a positive number of seconds")
        }

        if !reader.missing.isEmpty {
            throw ConfigError.missing(reader.missing)
        }
        if environment == .production && jwtSecret.utf8.count < 32 {
            throw ConfigError.invalid("JWT_SECRET", "must be at least 32 bytes")
        }
        if environment == .production && paymentProvider == "mock" {
            throw ConfigError.invalid("PAYMENT_PROVIDER", "'mock' is not allowed in production")
        }
        if environment == .production && paymentProvider != "disabled" && paymentWebhookSecret.utf8.count < 32 {
            throw ConfigError.invalid("PAYMENT_WEBHOOK_SECRET", "must be at least 32 bytes")
        }
        if environment == .production && appleAllowXcodeTransactions {
            throw ConfigError.invalid("APPLE_ALLOW_XCODE_TRANSACTIONS", "unsigned Xcode transactions are not allowed in production")
        }

        return AppConfig(
            databaseURL: databaseURL,
            jwtSecret: jwtSecret,
            appleBundleID: appleBundleID,
            googleClientID: googleClientID,
            publicBaseURL: publicBaseURL,
            mediaBaseURL: mediaBaseURL,
            storageDriver: storageDriver,
            localStorageRoot: localStorageRoot,
            s3: s3,
            bcryptCost: bcryptCost,
            accessTokenTTL: 15 * 60,
            refreshTokenTTL: 30 * 24 * 60 * 60,
            uploadURLTTL: 15 * 60,
            paymentProvider: paymentProvider,
            paymentWebhookSecret: paymentWebhookSecret,
            appleAppAppleID: appleAppAppleID,
            appleAllowXcodeTransactions: appleAllowXcodeTransactions,
            appleOnlineChecks: environment == .production,
            orderPaymentTimeout: TimeInterval(timeoutMinutes * 60),
            orderExpiryInterval: TimeInterval(intervalSeconds)
        )
    }
}

enum ConfigError: Error, CustomStringConvertible {
    case missing([String])
    case invalid(String, String)

    var description: String {
        switch self {
        case .missing(let keys): "Missing required environment variables: \(keys.joined(separator: ", "))"
        case .invalid(let key, let why): "Invalid environment variable \(key): \(why)"
        }
    }
}

/// Collects every missing variable so boot fails with one complete message.
private struct EnvironmentReader {
    let isProduction: Bool
    private(set) var missing: [String] = []

    init(isProduction: Bool) {
        self.isProduction = isProduction
    }

    func optional(_ key: String) -> String? {
        guard let value = Environment.get(key)?.trimmingCharacters(in: .whitespaces), !value.isEmpty else {
            return nil
        }
        return value
    }

    mutating func required(_ key: String, devDefault: String) -> String {
        if let value = optional(key) { return value }
        if isProduction { missing.append(key) }
        return devDefault
    }

    mutating func requiredAlways(_ key: String) -> String {
        if let value = optional(key) { return value }
        missing.append(key)
        return ""
    }
}

extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}

extension Application {
    private struct ConfigKey: StorageKey {
        typealias Value = AppConfig
    }

    var config: AppConfig {
        get {
            guard let config = storage[ConfigKey.self] else {
                fatalError("AppConfig not set; call configure(_:) first")
            }
            return config
        }
        set { storage[ConfigKey.self] = newValue }
    }
}

extension Request {
    var config: AppConfig { application.config }
}
