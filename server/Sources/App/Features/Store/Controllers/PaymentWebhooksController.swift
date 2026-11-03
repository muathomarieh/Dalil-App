import Fluent
import FluentSQL
import Vapor

/// `POST /v1/webhooks/payments/:provider` — signature verified by the provider, then applied
/// exactly once: the `payment_events` insert and the order transition share one transaction, so a
/// redelivered event is a no-op and a failed apply rolls back and can be retried by the provider.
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
            var orderID: UUID?
            if let reference = event.paymentReference {
                orderID = try await Order.query(on: tx)
                    .filter(\.$paymentProvider == provider.id)
                    .filter(\.$paymentReference == reference)
                    .first()?.id
            }
            let inserted = try await tx.sql.raw("""
                INSERT INTO payment_events (id, provider, event_id, type, order_id, payload, received_at)
                VALUES (\(bind: UUID()), \(bind: provider.id), \(bind: event.id), \(bind: event.type),
                        \(bind: orderID), \(bind: event.payload)::jsonb, now())
                ON CONFLICT (provider, event_id) DO NOTHING
                RETURNING id
                """).all()
            guard !inserted.isEmpty else { return true }

            guard let orderID else {
                if event.outcome != .ignored {
                    req.logger.warning("Payment event \(event.id) references unknown payment \(event.paymentReference ?? "-")")
                }
                return false
            }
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
}
