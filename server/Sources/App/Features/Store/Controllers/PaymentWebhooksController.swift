import Fluent
import FluentSQL
import Vapor

/// `POST /v1/webhooks/payments/:provider` — signature verified by the provider, then applied
/// exactly once: the `payment_events` insert and the order transition share one transaction, so a
/// redelivered event is a no-op and a failed apply rolls back and can be retried by the provider.
///
/// The order is resolved by the order id the provider echoes back (metadata) first, then by the
/// payment reference. An event about a payment whose order cannot be resolved yet (e.g. delivered
/// before checkout stored the reference) is **not** recorded: it answers 409 `conflict` so the
/// provider redelivers it later, when it can be applied.
struct PaymentWebhooksController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.on(
            .POST, "webhooks", "payments", ":provider",
            body: .collect(maxSize: "256kb"),
            use: receive
        )
    }

    struct Ack: Content {
        let received: Bool
        let duplicate: Bool
    }

    @Sendable
    func receive(req: Request) async throws -> Ack {
        let provider = req.application.paymentProvider
        guard provider.acceptsPayments, req.parameters.get("provider") == provider.id else {
            throw APIError.notFound("Unknown payment provider.")
        }
        let event = try await provider.parseWebhook(req)

        let duplicate = try await req.db.transaction { tx -> Bool in
            let orderID = try await Self.resolveOrder(event, provider: provider.id, on: tx)
            if orderID == nil, event.outcome != .ignored {
                req.logger.warning("Payment event \(event.id) (\(event.type)) references unknown payment \(event.paymentReference ?? "-") / order \(event.orderID?.wire ?? "-"); asking the provider to retry.")
                throw APIError.conflict("Unknown payment; retry later.")
            }
            let inserted = try await tx.sql.raw("""
                INSERT INTO payment_events (id, provider, event_id, type, order_id, payload, received_at)
                VALUES (\(bind: UUID()), \(bind: provider.id), \(bind: event.id), \(bind: event.type),
                        \(bind: orderID), \(bind: event.payload)::jsonb, now())
                ON CONFLICT (provider, event_id) DO NOTHING
                RETURNING id
                """).all()
            guard !inserted.isEmpty else { return true }
            guard let orderID else { return false }

            switch event.outcome {
            case .succeeded:
                do {
                    _ = try await OrderTransitions.markPaid(orderID: orderID, on: tx)
                } catch let error as APIError where error.status == .conflict {
                    // Paid after cancellation: needs a refund; record it and acknowledge.
                    req.logger.error("Payment succeeded for closed order \(orderID): refund required")
                }
            case .failed:
                try await OrderTransitions.cancelUnpaid(orderID: orderID, on: tx)
            case .ignored:
                break
            }
            return false
        }
        return Ack(received: true, duplicate: duplicate)
    }

    /// Order id from the event's metadata (must belong to this provider), else by payment reference.
    private static func resolveOrder(_ event: PaymentWebhookEvent, provider: String, on db: any Database) async throws -> UUID? {
        if let orderID = event.orderID,
           let order = try await Order.query(on: db)
               .filter(\.$id == orderID)
               .filter(\.$paymentProvider == provider)
               .first() {
            return order.id
        }
        guard let reference = event.paymentReference else { return nil }
        return try await Order.query(on: db)
            .filter(\.$paymentProvider == provider)
            .filter(\.$paymentReference == reference)
            .first()?.id
    }
}
