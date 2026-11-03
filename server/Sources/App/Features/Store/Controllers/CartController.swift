import Fluent
import FluentSQL
import Vapor

/// API.md §7.4 cart — physical goods and experiences only.
struct CartController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let cart = routes.grouped(AuthGuard()).grouped("me", "cart")
        cart.get(use: show)
        cart.put("items", ":productID", use: setQuantity)
        cart.delete(use: clear)
    }

    @Sendable
    func show(req: Request) async throws -> CartDTO {
        try await render(userID: try req.principal.userID, on: req.db)
    }

    @Sendable
    func setQuantity(req: Request) async throws -> CartDTO {
        let userID = try req.principal.userID
        let productID = try req.uuidParameter("productID", notFound: "Product not found.")
        try SetCartQuantityRequest.validate(content: req)
        let quantity = try req.content.decode(SetCartQuantityRequest.self).quantity

        if quantity == 0 {
            try await req.db.sql.raw("""
                DELETE FROM cart_items WHERE user_id = \(bind: userID) AND product_id = \(bind: productID)
                """).run()
            return try await render(userID: userID, on: req.db)
        }

        guard let product = try await Product.find(productID, on: req.db) else {
            throw APIError.notFound("Product not found.")
        }
        guard product.kind != .digital else {
            throw APIError.validation("Digital items are bought in the app with In-App Purchase, not through the cart.")
        }
        guard product.isActive else { throw APIError.validation("This product is no longer available.") }
        if let stock = product.stock, quantity > stock {
            throw APIError.validation(stock == 0 ? "This product is sold out." : "Only \(stock) left in stock.")
        }
        let otherCurrency = try await req.db.sql.raw("""
            SELECT p.currency FROM cart_items c JOIN products p ON p.id = c.product_id
            WHERE c.user_id = \(bind: userID) AND c.product_id <> \(bind: productID) AND p.currency <> \(bind: product.currency)
            LIMIT 1
            """).first()
        if otherCurrency != nil {
            throw APIError.validation("Your cart already contains items in another currency. One currency per order.")
        }

        try await req.db.sql.raw("""
            INSERT INTO cart_items (user_id, product_id, quantity, created_at, updated_at)
            VALUES (\(bind: userID), \(bind: productID), \(bind: quantity), now(), now())
            ON CONFLICT (user_id, product_id) DO UPDATE SET quantity = EXCLUDED.quantity, updated_at = now()
            """).run()
        return try await render(userID: userID, on: req.db)
    }

    @Sendable
    func clear(req: Request) async throws -> HTTPStatus {
        try await req.db.sql.raw("DELETE FROM cart_items WHERE user_id = \(bind: try req.principal.userID)").run()
        return .noContent
    }

    /// Lines in the order they were added. Inactive products stay visible (`isActive: false`) and
    /// are excluded from the subtotal; checkout rejects them.
    private func render(userID: UUID, on db: any Database) async throws -> CartDTO {
        let rows = try await db.sql.raw("""
            SELECT product_id, quantity FROM cart_items WHERE user_id = \(bind: userID)
            ORDER BY created_at, product_id
            """).all()
        let lines = try rows.map {
            (try $0.decode(column: "product_id", as: UUID.self), try $0.decode(column: "quantity", as: Int.self))
        }
        let products = try await Product.query(on: db).filter(\.$id ~~ lines.map(\.0)).all()
        let rendered = try await ProductCatalog(db: db).render(products, viewer: userID)
        let byID = Dictionary(rendered.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var items: [CartItemDTO] = []
        var subtotal: Int64 = 0
        for (productID, quantity) in lines {
            guard let product = byID[productID.wire] else { continue }
            items.append(CartItemDTO(product: product, quantity: quantity))
            if product.isActive { subtotal += product.priceMinor * Int64(quantity) }
        }
        return CartDTO(
            items: items,
            subtotalMinor: subtotal,
            currency: items.first?.product.currency ?? "JOD",
            itemCount: items.reduce(0) { $0 + $1.quantity }
        )
    }
}
