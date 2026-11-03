import AppStoreServerLibrary
import Crypto
import Foundation
import Vapor

/// The facts Dalil needs from a verified StoreKit 2 `signedTransaction`.
struct VerifiedAppleTransaction: Sendable, Equatable {
    let originalTransactionID: String
    let transactionID: String
    let bundleID: String
    /// App Store product identifier, e.g. `com.dalil.pro.monthly`.
    let productID: String
    let purchaseDate: Date
    let originalPurchaseDate: Date
    /// Auto-renewable subscriptions only.
    let expiresDate: Date?
    let revocationDate: Date?
    /// `appAccountToken` set by the app at purchase time (Dalil uses the user id).
    let appAccountToken: UUID?
    /// `Production`, `Sandbox`, `Xcode`, …
    let environment: String
}

enum AppleTransactionVerificationError: Error, Equatable {
    /// Signature, chain, bundle id or environment check failed. Never retry with the same JWS.
    case invalid(String)
    /// Transient failure (Apple OCSP unreachable). The client may retry.
    case retryable
}

/// Verifies StoreKit 2 JWS. Abstracted so tests can inject a fake.
protocol AppleTransactionVerifier: Sendable {
    func verify(signedTransaction: String) async throws -> VerifiedAppleTransaction
}

/// Production verifier built on Apple's `app-store-server-library-swift` `SignedDataVerifier`:
/// ES256 signature with the leaf key from `x5c`, chain validated (RFC 5280) up to a trusted root
/// (Apple Root CA - G3), Apple's intermediate / receipt-signing OIDs, optional OCSP revocation,
/// `bundleId` and `environment`.
///
/// One `SignedDataVerifier` exists per accepted environment. The unverified payload's
/// `environment` only selects which one to use — the selected verifier re-checks it after
/// signature verification, so a forged value can never bypass validation.
struct AppStoreTransactionVerifier: AppleTransactionVerifier {
    private let verifiers: [AppStoreEnvironment: SignedDataVerifier]

    var acceptedEnvironments: Set<AppStoreEnvironment> { Set(verifiers.keys) }

    /// - Parameters:
    ///   - rootCertificates: DER-encoded trust anchors (Apple Root CA - G3 in production).
    ///   - appAppleID: required to accept `Production` transactions; without it only Sandbox
    ///     (TestFlight / App Review / sandbox testers) is accepted.
    ///   - allowXcode: accept Xcode `.storekit` transactions, which are **not** Apple-signed.
    init(
        rootCertificates: [Data], bundleID: String, appAppleID: Int64?,
        allowXcode: Bool, onlineChecks: Bool
    ) throws {
        var environments: [AppStoreEnvironment] = [.sandbox]
        if appAppleID != nil { environments.append(.production) }
        if allowXcode { environments.append(.xcode) }

        var verifiers: [AppStoreEnvironment: SignedDataVerifier] = [:]
        for environment in environments {
            verifiers[environment] = try SignedDataVerifier(
                rootCertificates: rootCertificates,
                bundleId: bundleID,
                appAppleId: appAppleID,
                environment: environment,
                enableOnlineChecks: onlineChecks && environment != .xcode
            )
        }
        self.verifiers = verifiers
    }

    func verify(signedTransaction: String) async throws -> VerifiedAppleTransaction {
        guard let raw = Self.unverifiedEnvironment(of: signedTransaction) else {
            throw AppleTransactionVerificationError.invalid("INVALID_JWT_FORMAT")
        }
        guard let environment = AppStoreEnvironment(rawValue: raw), let verifier = verifiers[environment] else {
            throw AppleTransactionVerificationError.invalid("ENVIRONMENT_NOT_ACCEPTED(\(raw))")
        }

        switch await verifier.verifyAndDecodeTransaction(signedTransaction: signedTransaction) {
        case .invalid(.RETRYABLE_VERIFICATION_FAILURE):
            throw AppleTransactionVerificationError.retryable
        case .invalid(let error):
            throw AppleTransactionVerificationError.invalid(String(describing: error))
        case .valid(let payload):
            guard let originalTransactionID = payload.originalTransactionId,
                  let transactionID = payload.transactionId,
                  let bundleID = payload.bundleId,
                  let productID = payload.productId,
                  let purchaseDate = payload.purchaseDate
            else {
                throw AppleTransactionVerificationError.invalid("MISSING_FIELDS")
            }
            return VerifiedAppleTransaction(
                originalTransactionID: originalTransactionID,
                transactionID: transactionID,
                bundleID: bundleID,
                productID: productID,
                purchaseDate: purchaseDate,
                originalPurchaseDate: payload.originalPurchaseDate ?? purchaseDate,
                expiresDate: payload.expiresDate,
                revocationDate: payload.revocationDate,
                appAccountToken: payload.appAccountToken,
                environment: payload.rawEnvironment ?? environment.rawValue
            )
        }
    }

    private struct EnvironmentClaim: Decodable {
        let environment: String?
    }

    static func unverifiedEnvironment(of jws: String) -> String? {
        let segments = jws.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3,
              let data = Data(base64URLEncoded: String(segments[1])),
              let claim = try? JSONDecoder().decode(EnvironmentClaim.self, from: data)
        else { return nil }
        return claim.environment
    }
}

/// Apple Root CA - G3, bundled as `Resources/AppleRootCA-G3.pem`
/// (from https://www.apple.com/certificateauthority/) and pinned by SHA-256 fingerprint so a
/// tampered resource fails at boot instead of silently trusting another CA.
enum AppleRootCertificates {
    static let resourceName = "AppleRootCA-G3"
    static let sha256Fingerprint = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179"

    enum LoadError: Error, CustomStringConvertible {
        case missing
        case malformed
        case fingerprintMismatch(String)

        var description: String {
            switch self {
            case .missing: "Apple root certificate resource \(AppleRootCertificates.resourceName).pem is missing from the app bundle"
            case .malformed: "Apple root certificate resource is not a valid PEM certificate"
            case .fingerprintMismatch(let got): "Apple root certificate fingerprint mismatch (got \(got))"
            }
        }
    }

    static func load() throws -> [Data] {
        guard let url = Bundle.module.url(forResource: resourceName, withExtension: "pem") else {
            throw LoadError.missing
        }
        let der = try derFromPEM(String(contentsOf: url, encoding: .utf8))
        let fingerprint = SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
        guard fingerprint == sha256Fingerprint else { throw LoadError.fingerprintMismatch(fingerprint) }
        return [der]
    }

    static func derFromPEM(_ pem: String) throws -> Data {
        let body = pem
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard pem.contains("-----BEGIN CERTIFICATE-----"), let der = Data(base64Encoded: body), !der.isEmpty else {
            throw LoadError.malformed
        }
        return der
    }
}

extension Application {
    private struct AppleVerifierKey: StorageKey {
        typealias Value = any AppleTransactionVerifier
    }

    /// Set by `StoreFeature` at boot; tests may replace it.
    var appleTransactionVerifier: any AppleTransactionVerifier {
        get {
            guard let verifier = storage[AppleVerifierKey.self] else {
                fatalError("Apple transaction verifier not configured; call configure(_:) first")
            }
            return verifier
        }
        set { storage[AppleVerifierKey.self] = newValue }
    }
}
