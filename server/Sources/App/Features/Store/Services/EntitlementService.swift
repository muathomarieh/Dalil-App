import Fluent
import FluentSQL
import Vapor

/// Grants digital entitlements from verified StoreKit 2 transactions.
enum EntitlementService {
    /// Idempotent per `originalTransactionId`: re-posting the same (or an older) transaction
    /// never changes anything; a newer renewal / revocation updates the row. A transaction
    /// already linked to another Dalil account is rejected with 409.
    static func grant(_ tx: VerifiedAppleTransaction, to userID: UUID, on db: any Database) async throws {
        if let token = tx.appAccountToken, token != userID {
            throw APIError.forbidden("This purchase was made by another Dalil account.")
        }
        guard let product = try await Product.query(on: db)
            .filter(\.$appStoreProductID == tx.productID)
            .filter(\.$kind == .digital)
            .filter(\.$isActive == true)
            .first()
        else {
            throw APIError.validation("Unknown App Store product '\(tx.productID)'.")
        }
        let productID = try product.requireID()

        let rows = try await db.sql.raw("""
            INSERT INTO entitlements (
                id, user_id, product_id, app_store_product_id, original_transaction_id, transaction_id,
                purchased_at, latest_purchase_at, expires_at, revoked_at, environment, created_at, updated_at
            ) VALUES (
                \(bind: UUID()), \(bind: userID), \(bind: productID), \(bind: tx.productID),
                \(bind: tx.originalTransactionID), \(bind: tx.transactionID),
                \(bind: tx.originalPurchaseDate), \(bind: tx.purchaseDate), \(bind: tx.expiresDate),
                \(bind: tx.revocationDate), \(bind: tx.environment), now(), now()
            )
            ON CONFLICT (original_transaction_id) DO UPDATE SET
                product_id = EXCLUDED.product_id,
                app_store_product_id = EXCLUDED.app_store_product_id,
                transaction_id = EXCLUDED.transaction_id,
                latest_purchase_at = EXCLUDED.latest_purchase_at,
                expires_at = EXCLUDED.expires_at,
                revoked_at = EXCLUDED.revoked_at,
                environment = EXCLUDED.environment,
                updated_at = now()
            WHERE entitlements.user_id = EXCLUDED.user_id
              AND EXCLUDED.latest_purchase_at >= entitlements.latest_purchase_at
            RETURNING user_id
            """).all()
        guard rows.isEmpty else { return }

        // Nothing written: either a stale transaction for this user (fine) or another user's.
        let owner = try await Entitlement.query(on: db)
            .filter(\.$originalTransactionID == tx.originalTransactionID)
            .first()
        if let owner, owner.userID != userID {
            throw APIError.conflict("This purchase is already linked to another Dalil account.")
        }
    }

    /// The user's entitlements that currently unlock content (not revoked, not expired).
    static func active(for userID: UUID, on db: any Database) async throws -> [Entitlement] {
        try await db.sql.raw("""
            SELECT * FROM entitlements
            WHERE user_id = \(bind: userID)
              AND revoked_at IS NULL
              AND (expires_at IS NULL OR expires_at > now())
            ORDER BY purchased_at DESC, id DESC
            """).all(decodingFluent: Entitlement.self)
    }
}
