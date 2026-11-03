import JWT
import Vapor

/// The facts Dalil needs from a verified Apple / Google identity token.
struct VerifiedIdentity: Sendable {
    let subject: String
    let email: String?
    let emailVerified: Bool
    let name: String?
}

/// Verifies third-party identity tokens. Abstracted so tests can inject a fake.
protocol IdentityTokenVerifier: Sendable {
    func verify(_ token: String, provider: IdentityProvider, on req: Request) async throws -> VerifiedIdentity
}

/// Production verifier: signature checked against Apple/Google JWKS (fetched and cached by
/// vapor/jwt), plus `iss`, `exp` and `aud` (= iOS bundle id / Google iOS client id).
struct JWKSIdentityTokenVerifier: IdentityTokenVerifier {
    func verify(_ token: String, provider: IdentityProvider, on req: Request) async throws -> VerifiedIdentity {
        do {
            switch provider {
            case .apple:
                let claims = try await req.jwt.apple.verify(token, applicationIdentifier: req.config.appleBundleID)
                return VerifiedIdentity(
                    subject: claims.subject.value,
                    email: claims.email,
                    emailVerified: claims.emailVerified?.value ?? false,
                    name: nil
                )
            case .google:
                let claims = try await req.jwt.google.verify(token, applicationIdentifier: req.config.googleClientID)
                return VerifiedIdentity(
                    subject: claims.subject.value,
                    email: claims.email,
                    emailVerified: claims.emailVerified?.value ?? false,
                    name: claims.name
                )
            }
        } catch let error as JWTError {
            req.logger.info("Rejected \(provider.rawValue) identity token: \(error)")
            throw APIError.unauthorized("Invalid \(provider.rawValue) identity token.")
        }
    }
}

extension Application {
    private struct IdentityVerifierKey: StorageKey {
        typealias Value = any IdentityTokenVerifier
    }

    var identityVerifier: any IdentityTokenVerifier {
        get { storage[IdentityVerifierKey.self] ?? JWKSIdentityTokenVerifier() }
        set { storage[IdentityVerifierKey.self] = newValue }
    }
}
