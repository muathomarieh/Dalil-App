import Fluent
import FluentSQL
import Vapor

/// Allowed status transitions.
///
/// - Payment (system): `pendingPayment → paid` (order + every slice), `pendingPayment → cancelled`
///   on payment failure (stock restored).
/// - Seller, on their own slice: `paid → shipped | delivered | cancelled`, `shipped → delivered`.
///   Cancelling restores that slice's stock and, because the slice was paid, records a refund
///   (`refund_status = required`, `refund_minor` = slice subtotal + shipping share) that becomes
///   `refunded` once the provider confirms it (`OrderRefunds`). Unpaid slices cannot be touched by sellers.
/// - `orders.status` is then recomputed from the slices (`aggregate`).
enum OrderStateMachine {
    static func sellerCanTransition(from: OrderStatus, to: OrderStatus) -> Bool {
        switch (from, to) {
        case (.paid, .shipped), (.paid, .delivered), (.paid, .cancelled), (.shipped, .delivered): true
        default: false
        }
    }

    struct Slice: Sendable, Equatable {
        let status: OrderStatus
        let refund: RefundStatus

        init(_ status: OrderStatus, refund: RefundStatus = .none) {
            self.status = status
            self.refund = refund
        }
    }

    /// Buyer-facing order status from its slices (only meaningful once paid): `refunded` when every
    /// slice is cancelled and refunded, `cancelled` when every slice is cancelled, `delivered` /
    /// `shipped` when all live slices are, else `paid`.
    static func aggregate(_ slices: [Slice], current: OrderStatus) -> OrderStatus {
        guard current != .pendingPayment, current != .refunded, !slices.isEmpty else { return current }
        let live = slices.filter { $0.status != .cancelled }
        if live.isEmpty {
            return slices.allSatisfy { $0.refund == .refunded } ? .refunded : .cancelled
        }
        if live.allSatisfy({ $0.status == .delivered }) { return .delivered }
        if live.allSatisfy({ $0.status == .shipped || $0.status == .delivered }) { return .shipped }
        return .paid
    }
}

/// Transactional order transitions. Every method locks the order row first (`FOR UPDATE`), so
/// concurrent payment confirmations, webhooks and seller updates on one order are serialized.
/// Lock order is always: order → fulfillments → products (by id), which rules out deadlocks.
enum OrderTransitions {
    enum PaidResult: Equatable {
        case markedPaid
        case alreadyPaid
    }

    /// `pendingPayment → paid`. Idempotent for already-paid orders; 409 for cancelled ones.
    static func markPaid(orderID: UUID, on db: any Database) async throws -> PaidResult {
        try await db.transaction { tx in
            let order = try await lockOrder(orderID, on: tx)
            switch order.status {
            case .pendingPayment:
                try await tx.sql.raw("""
                    UPDATE orders SET status = 'paid', paid_at = now(), updated_at = now() WHERE id = \(bind: orderID)
                    """).run()
                try await tx.sql.raw("""
                    UPDATE order_fulfillments SET status = 'paid', updated_at = now()
                    WHERE order_id = \(bind: orderID) AND status = 'pendingPayment'
                    """).run()
                return .markedPaid
            case .paid, .shipped, .delivered:
                return .alreadyPaid
            case .cancelled, .refunded:
                throw APIError.conflict("This order was \(order.status.rawValue); it can no longer be paid.")
            }
        }
    }

    /// `pendingPayment → cancelled` after a failed payment; restores all stock. No-op otherwise.
    @discardableResult
    static func cancelUnpaid(orderID: UUID, on db: any Database) async throws -> Bool {
        try await db.transaction { tx in
            let order = try await lockOrder(orderID, on: tx)
            guard order.status == .pendingPayment else { return false }
            try await cancelLockedUnpaid(orderID: orderID, on: tx)
            return true
        }
    }

    /// Cancels abandoned checkouts: `pendingPayment` orders created before `cutoff` (stock restored).
    ///
    /// One order per transaction, claimed with `FOR UPDATE SKIP LOCKED`, so several server instances
    /// can run this concurrently without blocking each other or cancelling the same order twice, and
    /// an order that is being paid right now (row locked by `markPaid`) is simply skipped this round.
    /// A payment confirmed after expiry gets 409 from `markPaid`. Returns how many were cancelled.
    @discardableResult
    static func expireUnpaid(createdBefore cutoff: Date, limit: Int = 100, on db: any Database) async throws -> Int {
        var expired = 0
        while expired < limit {
            let didExpire = try await db.transaction { tx -> Bool in
                guard let row = try await tx.sql.raw("""
                    SELECT id FROM orders
                    WHERE status = 'pendingPayment' AND created_at < \(bind: cutoff)
                    ORDER BY created_at, id
                    LIMIT 1
                    FOR UPDATE SKIP LOCKED
                    """).first()
                else {
                    return false
                }
                try await cancelLockedUnpaid(orderID: try row.decode(column: "id", as: UUID.self), on: tx)
                return true
            }
            guard didExpire else { break }
            expired += 1
        }
        return expired
    }

    /// A seller moves their slice of an order. Returns the updated slice. Cancelling a paid slice
    /// records a `required` refund; the caller settles it with `OrderRefunds.settle` after commit.
    static func updateSlice(
        orderID: UUID, sellerID: UUID, to target: OrderStatus, trackingNumber: String?, on db: any Database
    ) async throws -> OrderFulfillment {
        try await db.transaction { tx in
            let order = try await lockOrder(orderID, on: tx)
            let slice = try await lockSlice(orderID: orderID, sellerID: sellerID, on: tx)

            let tracking = trackingNumber?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
            if slice.status == target {
                // Idempotent repeat; still allow attaching / correcting a tracking number.
                if let tracking, target == .shipped || target == .delivered { slice.trackingNumber = tracking }
            } else {
                guard OrderStateMachine.sellerCanTransition(from: slice.status, to: target) else {
                    throw APIError.conflict("Cannot change an order from \(slice.status.rawValue) to \(target.rawValue).")
                }
                if target == .cancelled {
                    try await cancelLockedPaidSlice(slice, order: order, on: tx)
                } else {
                    slice.status = target
                }
                if let tracking { slice.trackingNumber = tracking }
            }
            try await slice.save(on: tx)
            try await reaggregate(order, on: tx)
            return slice
        }
    }

    /// `paid → cancelled` for one seller's slice without a seller request (account deletion).
    /// Restores stock and records the refund. Returns the slice id when it was cancelled, `nil` if
    /// the slice was not `paid` any more (shipped, already cancelled…).
    static func cancelPaidSlice(orderID: UUID, sellerID: UUID, on db: any Database) async throws -> UUID? {
        try await db.transaction { tx in
            let order = try await lockOrder(orderID, on: tx)
            let slice = try await lockSlice(orderID: orderID, sellerID: sellerID, on: tx)
            guard slice.status == .paid else { return nil }
            try await cancelLockedPaidSlice(slice, order: order, on: tx)
            try await slice.save(on: tx)
            try await reaggregate(order, on: tx)
            return try slice.requireID()
        }
    }

    /// `required → refunded` once the provider returned the money. No-op for any other state.
    @discardableResult
    static func markRefunded(sliceID: UUID, on db: any Database) async throws -> Bool {
        try await db.transaction { tx in
            guard let row = try await tx.sql.raw("SELECT order_id FROM order_fulfillments WHERE id = \(bind: sliceID)").first() else {
                return false
            }
            let order = try await lockOrder(try row.decode(column: "order_id", as: UUID.self), on: tx)
            let updated = try await tx.sql.raw("""
                UPDATE order_fulfillments SET refund_status = 'refunded', updated_at = now()
                WHERE id = \(bind: sliceID) AND refund_status = 'required'
                RETURNING id
                """).all()
            guard !updated.isEmpty else { return false }
            try await reaggregate(order, on: tx)
            return true
        }
    }

    // MARK: - Helpers

    static func lockOrder(_ orderID: UUID, on tx: any Database) async throws -> Order {
        guard let order = try await tx.sql.select()
            .column("*")
            .from(Order.schema)
            .where("id", .equal, orderID)
            .for(.update)
            .first(decodingFluent: Order.self)
        else {
            throw APIError.notFound("Order not found.")
        }
        return order
    }

    private static func lockSlice(orderID: UUID, sellerID: UUID, on tx: any Database) async throws -> OrderFulfillment {
        guard let slice = try await tx.sql.select()
            .column("*")
            .from(OrderFulfillment.schema)
            .where("order_id", .equal, orderID)
            .where("seller_id", .equal, sellerID)
            .for(.update)
            .first(decodingFluent: OrderFulfillment.self)
        else {
            throw APIError.notFound("Order not found.")
        }
        return slice
    }

    /// Cancels a `paid` slice whose order and slice rows `tx` already holds: stock back, refund
    /// `required` for the slice subtotal plus its shipping share. The caller saves the slice.
    private static func cancelLockedPaidSlice(_ slice: OrderFulfillment, order: Order, on tx: any Database) async throws {
        guard let sellerID = slice.sellerID else { throw APIError.conflict("This order slice has no seller any more.") }
        try await restoreStock(orderID: try order.requireID(), sellerID: sellerID, on: tx)
        slice.status = .cancelled
        slice.refundStatus = .required
        slice.refundMinor = slice.subtotalMinor + (try await shippingShare(of: slice, order: order, on: tx))
    }

    /// The flat per-seller fee charged at checkout for this slice (only slices with physical goods
    /// ship), capped by what the order actually charged for shipping.
    private static func shippingShare(of slice: OrderFulfillment, order: Order, on tx: any Database) async throws -> Int64 {
        guard let sellerID = slice.sellerID else { return 0 }
        let row = try await tx.sql.raw("""
            SELECT EXISTS (
                SELECT 1 FROM order_items
                WHERE order_id = \(bind: try order.requireID()) AND seller_id = \(bind: sellerID) AND kind = 'physical'
            ) AS ships
            """).first()
        guard try row?.decode(column: "ships", as: Bool.self) == true else { return 0 }
        return min(StorePolicy.shipping(currency: order.currency, physicalSellerCount: 1), order.shippingMinor)
    }

    /// Recomputes `orders.status` from the slices of an order locked by `tx`.
    private static func reaggregate(_ order: Order, on tx: any Database) async throws {
        let slices = try await OrderFulfillment.query(on: tx)
            .filter(\.$order.$id == (try order.requireID()))
            .all()
            .map { OrderStateMachine.Slice($0.status, refund: $0.refundStatus) }
        let aggregate = OrderStateMachine.aggregate(slices, current: order.status)
        if aggregate != order.status {
            order.status = aggregate
            try await order.save(on: tx)
        }
    }

    /// `pendingPayment → cancelled` for an order row already locked by `tx`; restores all stock.
    private static func cancelLockedUnpaid(orderID: UUID, on tx: any Database) async throws {
        try await restoreStock(orderID: orderID, sellerID: nil, on: tx)
        try await tx.sql.raw("""
            UPDATE order_fulfillments SET status = 'cancelled', updated_at = now() WHERE order_id = \(bind: orderID)
            """).run()
        try await tx.sql.raw("""
            UPDATE orders SET status = 'cancelled', updated_at = now() WHERE id = \(bind: orderID)
            """).run()
    }

    /// Puts reserved quantities back for limited-stock products of an order (optionally one
    /// seller's slice). Products are locked in id order first to match checkout's lock order.
    private static func restoreStock(orderID: UUID, sellerID: UUID?, on tx: any Database) async throws {
        let sellerFilter: SQLQueryString = sellerID.map { "AND seller_id = \(bind: $0)" } ?? ""
        try await tx.sql.raw("""
            SELECT id FROM products
            WHERE id IN (SELECT product_id FROM order_items WHERE order_id = \(bind: orderID) \(sellerFilter))
              AND stock IS NOT NULL
            ORDER BY id FOR UPDATE
            """).run()
        try await tx.sql.raw("""
            UPDATE products p SET stock = p.stock + s.qty, updated_at = now()
            FROM (
                SELECT product_id, sum(quantity)::int AS qty FROM order_items
                WHERE order_id = \(bind: orderID) AND product_id IS NOT NULL \(sellerFilter)
                GROUP BY product_id
            ) s
            WHERE p.id = s.product_id AND p.stock IS NOT NULL
            """).run()
    }
}
