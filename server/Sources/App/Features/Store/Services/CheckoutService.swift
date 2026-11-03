import Fluent
import FluentPostgresDriver
import FluentSQL
import Vapor

/// `POST /me/orders`.
///
/// 1. Replay: an order with the same `(buyer, idempotencyKey)` is returned as-is.
/// 2. One transaction: lock the cart rows, lock the products (`FOR UPDATE`, id order), validate
///    (active, not digital, stock, single currency, address for physical goods), snapshot prices,
///    decrement stock, insert order + items + per-seller fulfillments, clear the cart.
///    Concurrent checkouts of the last unit serialize on the product row lock; the loser sees the
///    decremented stock and gets 422. A concurrent duplicate key hits the unique constraint and
///    falls back to the replay path.
/// 3. After commit: create the provider payment and store its reference. Deliberately outside the
///    transaction so no network call runs while product rows are locked; if it fails the order
///    stays `pendingPayment` and retrying with the same key creates the payment then.
struct CheckoutService {
    let db: any Database
    let provider: any PaymentProvider
    let logger: Logger

    struct Result {
        let order: Order
        let payment: PaymentDTO
    }

    func checkout(buyerID: UUID, request: CheckoutRequest) async throws -> Result {
        let key = request.idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw APIError.validation("idempotencyKey must not be blank.") }
        let address = try request.shippingAddress.map(StorePolicy.normalized)

        if let existing = try await findOrder(buyerID: buyerID, key: key) {
            return try await withPayment(existing)
        }

        let orderID: UUID
        do {
            orderID = try await db.transaction { tx in
                try await placeOrder(buyerID: buyerID, key: key, address: address, on: tx)
            }
        } catch let error as PSQLError where error.isUniqueViolation {
            guard let existing = try await findOrder(buyerID: buyerID, key: key) else { throw error }
            return try await withPayment(existing)
        }
        guard let order = try await loadOrder(orderID) else { throw APIError.notFound("Order not found.") }
        return try await withPayment(order)
    }

    // MARK: - Transaction body

    private struct Line {
        let product: Product
        let sellerID: UUID
        let quantity: Int
        let totalMinor: Int64
    }

    private func placeOrder(buyerID: UUID, key: String, address: Address?, on tx: any Database) async throws -> UUID {
        let cartRows = try await tx.sql.select()
            .columns("product_id", "quantity")
            .from("cart_items")
            .where("user_id", .equal, buyerID)
            .orderBy("product_id")
            .for(.update)
            .all()
        // A concurrent request with the same key may have committed while we waited for the cart
        // lock (and emptied the cart); this statement sees its commit, so replay that order.
        if let existing = try await Order.query(on: tx)
            .filter(\.$buyerID == buyerID)
            .filter(\.$idempotencyKey == key)
            .first() {
            return try existing.requireID()
        }
        var quantities: [UUID: Int] = [:]
        for row in cartRows {
            quantities[try row.decode(column: "product_id", as: UUID.self)] = try row.decode(column: "quantity", as: Int.self)
        }
        guard !quantities.isEmpty else { throw APIError.validation("Your cart is empty.") }

        let products = try await tx.sql.select()
            .column("*")
            .from(Product.schema)
            .where("id", .in, Array(quantities.keys))
            .orderBy("id")
            .for(.update)
            .all(decodingFluent: Product.self)

        var lines: [Line] = []
        for product in products {
            let id = try product.requireID()
            guard let quantity = quantities[id] else { continue }
            guard product.isActive else {
                throw APIError.validation("'\(product.title)' is no longer available.")
            }
            guard product.kind != .digital, let sellerID = product.sellerID else {
                throw APIError.validation("'\(product.title)' can only be bought in the app (In-App Purchase).")
            }
            if let stock = product.stock, quantity > stock {
                throw APIError.validation(stock == 0
                    ? "'\(product.title)' is sold out."
                    : "Only \(stock) of '\(product.title)' left.")
            }
            let (total, overflow) = product.priceMinor.multipliedReportingOverflow(by: Int64(quantity))
            guard !overflow else { throw APIError.validation("Order total is too large.") }
            lines.append(Line(product: product, sellerID: sellerID, quantity: quantity, totalMinor: total))
        }
        guard !lines.isEmpty else { throw APIError.validation("Your cart is empty.") }

        let currencies = Set(lines.map(\.product.currency))
        guard currencies.count == 1, let currency = currencies.first else {
            throw APIError.validation("All items in one order must use the same currency (found \(currencies.sorted().joined(separator: ", "))).")
        }
        let physicalSellers = Set(lines.filter { $0.product.kind == .physical }.map(\.sellerID))
        if !physicalSellers.isEmpty && address == nil {
            throw APIError.validation("shippingAddress is required for physical items.")
        }

        var subtotal: Int64 = 0
        var sliceTotals: [UUID: Int64] = [:]
        for line in lines {
            let (sum, overflow) = subtotal.addingReportingOverflow(line.totalMinor)
            guard !overflow else { throw APIError.validation("Order total is too large.") }
            subtotal = sum
            sliceTotals[line.sellerID, default: 0] += line.totalMinor
        }
        let shipping = StorePolicy.shipping(currency: currency, physicalSellerCount: physicalSellers.count)

        // Stock: validated above under the row lock; the CHECK (stock >= 0) is the safety net.
        for line in lines where line.product.stock != nil {
            try await tx.sql.raw("""
                UPDATE products SET stock = stock - \(bind: line.quantity), updated_at = now()
                WHERE id = \(bind: try line.product.requireID()) AND stock IS NOT NULL
                """).run()
        }

        let order = Order()
        order.buyerID = buyerID
        order.status = .pendingPayment
        order.subtotalMinor = subtotal
        order.shippingMinor = shipping
        order.totalMinor = subtotal + shipping
        order.currency = currency
        order.shippingAddress = address
        order.idempotencyKey = key
        order.paymentProvider = provider.id
        try await order.create(on: tx)
        let orderID = try order.requireID()

        for line in lines {
            let item = OrderItem()
            item.$order.id = orderID
            item.productID = try line.product.requireID()
            item.sellerID = line.sellerID
            item.kind = line.product.kind
            item.title = line.product.title
            item.imageURL = line.product.imageURLs.first
            item.unitPriceMinor = line.product.priceMinor
            item.quantity = line.quantity
            try await item.create(on: tx)
        }
        for (sellerID, total) in sliceTotals.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            let slice = OrderFulfillment()
            slice.$order.id = orderID
            slice.sellerID = sellerID
            slice.status = .pendingPayment
            slice.subtotalMinor = total
            slice.currency = currency
            try await slice.create(on: tx)
        }

        try await tx.sql.raw("DELETE FROM cart_items WHERE user_id = \(bind: buyerID)").run()
        return orderID
    }

    // MARK: - Payment

    private func withPayment(_ order: Order) async throws -> Result {
        if let reference = order.paymentReference {
            return Result(order: order, payment: try await provider.payment(reference: reference, orderStatus: order.status))
        }
        guard order.status == .pendingPayment else {
            throw APIError.conflict("This order has no payment and is \(order.status.rawValue).")
        }
        let orderID = try order.requireID()
        guard let buyerID = order.buyerID else { throw APIError.notFound("Order not found.") }
        let created: ProviderPayment
        do {
            created = try await provider.createPayment(for: PaymentIntent(
                orderID: orderID, buyerID: buyerID, amountMinor: order.totalMinor, currency: order.currency
            ))
        } catch let error as APIError {
            throw error
        } catch {
            logger.report(error: error)
            throw APIError(.paymentRequired, .paymentFailed, "Could not start the payment. Retry with the same idempotencyKey.")
        }
        // One statement records the created payment. Until it lands, a webhook for it resolves the
        // order by the order id the provider carries as metadata, or gets 409 and is redelivered.
        // First writer wins if two replays race; the loser reports the stored reference.
        try await db.sql.raw("""
            UPDATE orders SET payment_reference = \(bind: created.reference), updated_at = now()
            WHERE id = \(bind: orderID) AND payment_reference IS NULL
            """).run()
        guard let fresh = try await loadOrder(orderID) else { throw APIError.notFound("Order not found.") }
        if fresh.paymentReference == created.reference {
            return Result(order: fresh, payment: created.payment)
        }
        return try await withPayment(fresh)
    }

    private func findOrder(buyerID: UUID, key: String) async throws -> Order? {
        try await Order.query(on: db)
            .filter(\.$buyerID == buyerID)
            .filter(\.$idempotencyKey == key)
            .with(\.$items)
            .with(\.$fulfillments)
            .first()
    }

    private func loadOrder(_ id: UUID) async throws -> Order? {
        try await Order.query(on: db).filter(\.$id == id).with(\.$items).with(\.$fulfillments).first()
    }
}
