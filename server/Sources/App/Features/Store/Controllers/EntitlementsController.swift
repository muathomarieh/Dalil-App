import Fluent
import Vapor

/// API.md §7.5 — StoreKit 2 digital purchases.
struct EntitlementsController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let entitlements = routes.grouped(AuthGuard()).grouped("me", "entitlements")
        entitlements.get(use: list)
        entitlements.post("apple", use: grantApple)
    }

    @Sendable
    func list(req: Request) async throws -> [EntitlementDTO] {
        try await EntitlementService.active(for: try req.principal.userID, on: req.db).map(EntitlementDTO.init)
    }

    @Sendable
    func grantApple(req: Request) async throws -> [EntitlementDTO] {
        let userID = try req.principal.userID
        try AppleEntitlementRequest.validate(content: req)
        let body = try req.content.decode(AppleEntitlementRequest.self)

        let transaction: VerifiedAppleTransaction
        do {
            transaction = try await req.application.appleTransactionVerifier.verify(signedTransaction: body.signedTransaction)
        } catch AppleTransactionVerificationError.retryable {
            throw APIError(.serviceUnavailable, .unavailable, "Could not reach Apple to verify this purchase. Try again shortly.")
        } catch AppleTransactionVerificationError.invalid(let why) {
            req.logger.info("Rejected StoreKit transaction: \(why)")
            throw APIError.validation("signedTransaction failed verification (\(why)).")
        }

        try await EntitlementService.grant(transaction, to: userID, on: req.db)
        return try await EntitlementService.active(for: userID, on: req.db).map(EntitlementDTO.init)
    }
}
