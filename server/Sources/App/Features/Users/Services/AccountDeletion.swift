import Fluent
import FluentSQL
import Vapor

/// `DELETE /me` (API.md §2). One transaction, before the user row goes:
///
/// 1. The user's own `pendingPayment` orders are cancelled and their stock restored.
/// 2. As a seller: every `paid` slice is cancelled with a `required` refund and its stock restored
///    (shipped / delivered slices stay as they are — the goods are already on their way).
/// 3. The shipping address of the user's orders is redacted to `city` + `country`.
/// 4. The user row is deleted. Owned rows (identities, refresh tokens, posts, likes, achievements,
///    cart, seller profile, products) cascade; orders and slices stay with `buyer_id` /
///    `seller_id` set to `NULL`, so the other side keeps its history.
///
/// Refunds are settled with the payment provider after commit (`OrderRefunds`).
struct AccountDeletion {
    let db: any Database
    let provider: any PaymentProvider
    let logger: Logger

    func delete(userID: UUID) async throws {
        let refunds: [UUID] = try await db.transaction { tx in
            // Serializes with a concurrent checkout of this user (which locks the cart rows, not the user).
            try await tx.sql.raw("SELECT id FROM users WHERE id = \(bind: userID) FOR UPDATE").run()

            let pending = try await tx.sql.raw("""
                SELECT id FROM orders WHERE buyer_id = \(bind: userID) AND status = 'pendingPayment' ORDER BY id
                """).all().map { try $0.decode(column: "id", as: UUID.self) }
            for orderID in pending {
                try await OrderTransitions.cancelUnpaid(orderID: orderID, on: tx)
            }

            var refunds: [UUID] = []
            if let seller = try await tx.sql.raw("SELECT id FROM seller_profiles WHERE user_id = \(bind: userID)").first() {
                let sellerID = try seller.decode(column: "id", as: UUID.self)
                let paid = try await tx.sql.raw("""
                    SELECT order_id FROM order_fulfillments
                    WHERE seller_id = \(bind: sellerID) AND status = 'paid' ORDER BY order_id
                    """).all().map { try $0.decode(column: "order_id", as: UUID.self) }
                for orderID in paid {
                    if let sliceID = try await OrderTransitions.cancelPaidSlice(orderID: orderID, sellerID: sellerID, on: tx) {
                        refunds.append(sliceID)
                    }
                }
            }

            try await tx.sql.raw("""
                UPDATE orders SET
                    shipping_address = jsonb_build_object(
                        'fullName', '', 'phone', '', 'line1', '',
                        'city', shipping_address->'city', 'country', shipping_address->'country'
                    ),
                    updated_at = now()
                WHERE buyer_id = \(bind: userID) AND shipping_address IS NOT NULL
                """).run()

            try await tx.sql.raw("DELETE FROM users WHERE id = \(bind: userID)").run()
            return refunds
        }
        await OrderRefunds.settle(refunds, provider: provider, on: db, logger: logger)
    }
}
