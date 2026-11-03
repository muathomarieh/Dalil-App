import Fluent
import SQLKit

/// Orders outlive the accounts on either side of them (API.md §2 `DELETE /me`, §7.3).
///
/// `orders.buyer_id` and `order_fulfillments.seller_id` were `NOT NULL … ON DELETE CASCADE`, so deleting
/// a buyer silently dropped their unpaid orders (stock never restored) and deleting a seller removed
/// paid slices other people still need. Both become nullable `ON DELETE SET NULL`; `DELETE /me`
/// settles and redacts the orders before the user row goes (`AccountDeletion`).
struct OrdersSurviveAccountDeletion: AsyncMigration {
    var name: String { "2026_11_05_0900_OrdersSurviveAccountDeletion" }

    func prepare(on database: any Database) async throws {
        try await database.execute([
            "ALTER TABLE orders ALTER COLUMN buyer_id DROP NOT NULL",
            "ALTER TABLE orders DROP CONSTRAINT orders_buyer_id_fkey",
            """
            ALTER TABLE orders ADD CONSTRAINT orders_buyer_id_fkey
                FOREIGN KEY (buyer_id) REFERENCES users(id) ON DELETE SET NULL
            """,
            "ALTER TABLE order_fulfillments ALTER COLUMN seller_id DROP NOT NULL",
            "ALTER TABLE order_fulfillments DROP CONSTRAINT order_fulfillments_seller_id_fkey",
            """
            ALTER TABLE order_fulfillments ADD CONSTRAINT order_fulfillments_seller_id_fkey
                FOREIGN KEY (seller_id) REFERENCES seller_profiles(id) ON DELETE SET NULL
            """,
        ])
    }

    /// Back to cascading deletes: rows orphaned in the meantime go, as the old schema would have done.
    func revert(on database: any Database) async throws {
        try await database.execute([
            "DELETE FROM order_fulfillments WHERE seller_id IS NULL",
            "DELETE FROM orders WHERE buyer_id IS NULL",
            "ALTER TABLE order_fulfillments DROP CONSTRAINT order_fulfillments_seller_id_fkey",
            """
            ALTER TABLE order_fulfillments ADD CONSTRAINT order_fulfillments_seller_id_fkey
                FOREIGN KEY (seller_id) REFERENCES seller_profiles(id) ON DELETE CASCADE
            """,
            "ALTER TABLE order_fulfillments ALTER COLUMN seller_id SET NOT NULL",
            "ALTER TABLE orders DROP CONSTRAINT orders_buyer_id_fkey",
            """
            ALTER TABLE orders ADD CONSTRAINT orders_buyer_id_fkey
                FOREIGN KEY (buyer_id) REFERENCES users(id) ON DELETE CASCADE
            """,
            "ALTER TABLE orders ALTER COLUMN buyer_id SET NOT NULL",
        ])
    }
}

/// Refund bookkeeping per slice (API.md §7.3 `SellerOrder.refundStatus`). Cancelling a **paid**
/// slice sets `required` with `refund_minor` = slice subtotal + its shipping share; it becomes
/// `refunded` once the payment provider confirms the refund.
struct AddFulfillmentRefunds: AsyncMigration {
    var name: String { "2026_11_05_0910_AddFulfillmentRefunds" }

    func prepare(on database: any Database) async throws {
        var statuses = database.enum("refund_status")
        for status in RefundStatus.allCases { statuses = statuses.case(status.rawValue) }
        _ = try await statuses.create()
        try await database.execute([
            """
            ALTER TABLE order_fulfillments
                ADD COLUMN refund_status refund_status NOT NULL DEFAULT 'none',
                ADD COLUMN refund_minor bigint NOT NULL DEFAULT 0 CHECK (refund_minor >= 0)
            """,
            """
            CREATE INDEX order_fulfillments_refund_required_idx ON order_fulfillments (order_id)
                WHERE refund_status = 'required'
            """,
        ])
    }

    func revert(on database: any Database) async throws {
        try await database.execute([
            "ALTER TABLE order_fulfillments DROP COLUMN IF EXISTS refund_status, DROP COLUMN IF EXISTS refund_minor",
        ])
        try await database.enum("refund_status").delete()
    }
}
