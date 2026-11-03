import Fluent
import Vapor

/// API.md §7.4 checkout and the buyer's orders.
struct OrdersController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let orders = routes.grouped(AuthGuard()).grouped("me", "orders")
        orders.post(use: checkout)
        orders.get(use: list)
        orders.get(":orderID", use: show)
        orders.post(":orderID", "confirm-payment", use: confirmPayment)
    }

    @Sendable
    func checkout(req: Request) async throws -> Response {
        guard req.application.paymentProvider.acceptsPayments else { throw PaymentProviders.checkoutUnavailable }
        try CheckoutRequest.validate(content: req)
        let body = try req.content.decode(CheckoutRequest.self)
        let service = CheckoutService(db: req.db, provider: req.application.paymentProvider, logger: req.logger)
        let result = try await service.checkout(buyerID: try req.principal.userID, request: body)
        return try await CheckoutResponse(order: try OrderDTO(result.order), payment: result.payment)
            .encodeResponse(status: .created, for: req)
    }

    @Sendable
    func list(req: Request) async throws -> Page<OrderDTO> {
        let result = try await Order.query(on: req.db)
            .filter(\.$buyerID == (try req.principal.userID))
            .with(\.$items)
            .with(\.$fulfillments)
            .paginate(try req.pageRequest())
        return Page(items: try result.items.map(OrderDTO.init), nextCursor: result.nextCursor)
    }

    @Sendable
    func show(req: Request) async throws -> OrderDTO {
        try OrderDTO(try await findOwnedOrder(req))
    }

    /// Dev `mock` provider marks the order paid. Real providers report `.pending` here and settle
    /// via the webhook. Idempotent for orders that are already paid.
    @Sendable
    func confirmPayment(req: Request) async throws -> OrderDTO {
        guard req.application.paymentProvider.acceptsPayments else { throw PaymentProviders.checkoutUnavailable }
        let order = try await findOwnedOrder(req)
        let body = (try? req.content.decode(ConfirmPaymentRequest.self)) ?? ConfirmPaymentRequest(providerReference: nil)
        let orderID = try order.requireID()

        switch order.status {
        case .paid, .shipped, .delivered:
            return try OrderDTO(order)
        case .cancelled, .refunded:
            throw APIError.conflict("This order was \(order.status.rawValue); it can no longer be paid.")
        case .pendingPayment:
            break
        }
        let provider = req.application.paymentProvider
        guard order.paymentProvider == provider.id, let reference = order.paymentReference else {
            throw APIError(.paymentRequired, .paymentFailed, "This order has no active payment. Retry checkout with the same idempotencyKey.")
        }

        switch try await provider.confirm(reference: reference, providerReference: body.providerReference) {
        case .succeeded:
            _ = try await OrderTransitions.markPaid(orderID: orderID, on: req.db)
        case .pending:
            break
        case .failed(let reason):
            throw APIError(.paymentRequired, .paymentFailed, reason)
        }
        return try OrderDTO(try await findOwnedOrder(req))
    }

    private func findOwnedOrder(_ req: Request) async throws -> Order {
        let id = try req.uuidParameter("orderID", notFound: "Order not found.")
        guard let order = try await Order.query(on: req.db)
            .filter(\.$id == id)
            .filter(\.$buyerID == (try req.principal.userID))
            .with(\.$items)
            .with(\.$fulfillments)
            .first()
        else {
            throw APIError.notFound("Order not found.")
        }
        return order
    }
}
