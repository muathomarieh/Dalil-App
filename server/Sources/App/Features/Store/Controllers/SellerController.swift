import Fluent
import Vapor

/// API.md §7.3 — Business accounts only (403 otherwise). Sellers list physical goods and
/// experiences; digital items are Dalil-only (422).
struct SellerController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let seller = routes.grouped(AuthGuard()).grouped("me", "seller")
        seller.get(use: showProfile)
        seller.put(use: upsertProfile)
        seller.get("stats", use: stats)
        seller.get("products", use: listProducts)
        seller.post("products", use: createProduct)
        seller.patch("products", ":productID", use: updateProduct)
        seller.delete("products", ":productID", use: deleteProduct)
        seller.get("orders", use: listOrders)
        seller.patch("orders", ":orderID", use: updateOrder)
    }

    // MARK: - Profile

    @Sendable
    func showProfile(req: Request) async throws -> SellerProfileDTO {
        try await ProductCatalog(db: req.db).render(try await req.requireSellerProfile())
    }

    @Sendable
    func upsertProfile(req: Request) async throws -> SellerProfileDTO {
        let user = try await req.requireBusinessUser()
        try UpsertSellerProfileRequest.validate(content: req)
        let body = try req.content.decode(UpsertSellerProfileRequest.self)

        let storeName = body.storeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let city = body.city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !storeName.isEmpty else { throw APIError.validation("storeName must not be empty.") }
        guard !city.isEmpty else { throw APIError.validation("city must not be empty.") }
        let policy = MediaURLPolicy(config: req.config)
        let logoURL = body.logoURL?.nonEmpty
        let coverURL = body.coverURL?.nonEmpty
        if let logoURL { try policy.validate(logoURL, field: "logoURL") }
        if let coverURL { try policy.validate(coverURL, field: "coverURL") }

        let userID = try user.requireID()
        let profile = try await SellerProfile.query(on: req.db).filter(\.$user.$id == userID).first()
            ?? SellerProfile(userID: userID, storeName: storeName, bio: "", logoURL: nil, coverURL: nil, city: city)
        profile.storeName = storeName
        profile.bio = body.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.logoURL = logoURL
        profile.coverURL = coverURL
        profile.city = city
        try await profile.save(on: req.db)
        return try await ProductCatalog(db: req.db).render(profile)
    }

    /// Dashboard numbers. "This month" is the current calendar month in UTC; revenue counts the
    /// seller's paid / shipped / delivered slices created in it, in the currency they earned most in
    /// (JOD when there is none yet), so mixed-currency sellers never get a meaningless sum.
    @Sendable
    func stats(req: Request) async throws -> SellerStatsDTO {
        let sellerID = try (try await req.requireSellerProfile()).requireID()
        let sql = try req.db.sql

        let products = try await sql.raw("""
            SELECT count(*) FILTER (WHERE is_active)::int AS active, count(*) FILTER (WHERE NOT is_active)::int AS inactive
            FROM products WHERE seller_id = \(bind: sellerID)
            """).first()
        let open = try await sql.raw("""
            SELECT count(*)::int AS n FROM order_fulfillments
            WHERE seller_id = \(bind: sellerID) AND status IN ('paid', 'shipped')
            """).first()
        let revenue = try await sql.raw("""
            SELECT currency, sum(subtotal_minor)::bigint AS total FROM order_fulfillments
            WHERE seller_id = \(bind: sellerID)
              AND status IN ('paid', 'shipped', 'delivered')
              AND created_at >= date_trunc('month', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC'
            GROUP BY currency ORDER BY total DESC, currency LIMIT 1
            """).first()

        return SellerStatsDTO(
            activeProducts: try products?.decode(column: "active", as: Int.self) ?? 0,
            inactiveProducts: try products?.decode(column: "inactive", as: Int.self) ?? 0,
            openOrders: try open?.decode(column: "n", as: Int.self) ?? 0,
            revenueThisMonthMinor: try revenue?.decode(column: "total", as: Int64.self) ?? 0,
            currency: try revenue?.decode(column: "currency", as: String.self) ?? StorePolicy.defaultCurrency
        )
    }

    // MARK: - Products

    @Sendable
    func listProducts(req: Request) async throws -> Page<ProductDTO> {
        let profile = try await req.requireSellerProfile()
        let result = try await Product.query(on: req.db)
            .filter(\.$sellerID == (try profile.requireID()))
            .paginate(try req.pageRequest())
        let items = try await ProductCatalog(db: req.db).render(result.items, viewer: try req.principal.userID)
        return Page(items: items, nextCursor: result.nextCursor)
    }

    @Sendable
    func createProduct(req: Request) async throws -> Response {
        let profile = try await req.requireSellerProfile()
        try CreateProductRequest.validate(content: req)
        let body = try req.content.decode(CreateProductRequest.self)

        let product = Product()
        product.sellerID = try profile.requireID()
        product.kind = body.kind
        product.category = body.category
        product.title = body.title
        product.productDescription = body.description
        product.priceMinor = body.priceMinor
        product.currency = body.currency
        product.imageURLs = body.imageURLs
        product.stock = body.stock
        product.placeID = body.placeId
        product.city = body.city
        product.rating = 0
        product.reviewCount = 0
        product.isActive = true
        try await normalizeAndValidate(product, req: req)
        try await product.create(on: req.db)

        let dto = try await ProductCatalog(db: req.db).render(product, viewer: try req.principal.userID)
        return try await dto.encodeResponse(status: .created, for: req)
    }

    @Sendable
    func updateProduct(req: Request) async throws -> ProductDTO {
        let product = try await findOwnedProduct(req)
        try UpdateProductRequest.validate(content: req)
        let body = try req.content.decode(UpdateProductRequest.self)

        if let kind = body.kind { product.kind = kind }
        if let category = body.category { product.category = category }
        if let title = body.title { product.title = title }
        if let description = body.description { product.productDescription = description }
        if let priceMinor = body.priceMinor { product.priceMinor = priceMinor }
        if let currency = body.currency { product.currency = currency }
        if let imageURLs = body.imageURLs { product.imageURLs = imageURLs }
        product.stock = body.stock.applied(to: product.stock)
        product.placeID = body.placeId.applied(to: product.placeID)
        product.city = body.city.applied(to: product.city)
        if let isActive = body.isActive { product.isActive = isActive }
        try await normalizeAndValidate(product, req: req)
        try await product.save(on: req.db)

        return try await ProductCatalog(db: req.db).render(product, viewer: try req.principal.userID)
    }

    /// Soft delete: the product disappears from listings but order history keeps working.
    @Sendable
    func deleteProduct(req: Request) async throws -> HTTPStatus {
        let product = try await findOwnedProduct(req)
        if product.isActive {
            product.isActive = false
            try await product.save(on: req.db)
        }
        return .noContent
    }

    // MARK: - Orders

    @Sendable
    func listOrders(req: Request) async throws -> Page<SellerOrderDTO> {
        let profile = try await req.requireSellerProfile()
        let query = OrderFulfillment.query(on: req.db).filter(\.$sellerID == (try profile.requireID()))
        if let raw = req.query[String.self, at: "status"], !raw.isEmpty {
            guard let status = OrderStatus(rawValue: raw) else { throw APIError.badRequest("Unknown status '\(raw)'.") }
            query.filter(\.$status == status)
        }
        let result = try await query.paginate(try req.pageRequest())
        return Page(items: try await renderSellerOrders(result.items, on: req.db), nextCursor: result.nextCursor)
    }

    @Sendable
    func updateOrder(req: Request) async throws -> SellerOrderDTO {
        let profile = try await req.requireSellerProfile()
        let orderID = try req.uuidParameter("orderID", notFound: "Order not found.")
        try UpdateSellerOrderRequest.validate(content: req)
        let body = try req.content.decode(UpdateSellerOrderRequest.self)

        var slice = try await OrderTransitions.updateSlice(
            orderID: orderID, sellerID: try profile.requireID(), to: body.status,
            trackingNumber: body.trackingNumber, on: req.db
        )
        if slice.refundStatus == .required {
            // Cancelled a paid slice: refund it now that the cancellation is committed.
            let sliceID = try slice.requireID()
            await OrderRefunds.settle([sliceID], provider: req.application.paymentProvider, on: req.db, logger: req.logger)
            slice = try await OrderFulfillment.find(sliceID, on: req.db) ?? slice
        }
        guard let rendered = try await renderSellerOrders([slice], on: req.db).first else {
            throw APIError.notFound("Order not found.")
        }
        return rendered
    }

    // MARK: - Helpers

    private func findOwnedProduct(_ req: Request) async throws -> Product {
        let profile = try await req.requireSellerProfile()
        let id = try req.uuidParameter("productID", notFound: "Product not found.")
        guard let product = try await Product.find(id, on: req.db) else { throw APIError.notFound("Product not found.") }
        guard product.sellerID == (try profile.requireID()) else {
            throw APIError.forbidden("Only the seller who listed this product can change it.")
        }
        return product
    }

    /// Validates the final state of a seller product (create and every patch).
    private func normalizeAndValidate(_ product: Product, req: Request) async throws {
        guard product.kind != .digital else {
            throw APIError.validation("Digital items are sold only by Dalil via In-App Purchase.")
        }
        guard !ProductCategory.digitalOnly.contains(product.category) else {
            throw APIError.validation("Category '\(product.category.rawValue)' is reserved for Dalil digital items.")
        }
        product.title = product.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !product.title.isEmpty else { throw APIError.validation("title must not be empty.") }
        product.productDescription = product.productDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        product.currency = try StorePolicy.normalizedCurrency(product.currency)
        product.city = product.city?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        if let city = product.city, city.count > StoreLimits.maxCity {
            throw APIError.validation("city must be at most \(StoreLimits.maxCity) characters.")
        }
        if let stock = product.stock {
            guard product.kind == .physical else {
                throw APIError.validation("stock applies to physical products only.")
            }
            guard (0...StoreLimits.maxStock).contains(stock) else {
                throw APIError.validation("stock must be between 0 and \(StoreLimits.maxStock).")
            }
        }
        let policy = MediaURLPolicy(config: req.config)
        for url in product.imageURLs { try policy.validate(url, field: "imageURLs") }
        if let placeID = product.placeID, try await Place.find(placeID, on: req.db) == nil {
            throw APIError.validation("placeId does not reference an existing place.")
        }
    }

    /// Builds `SellerOrder`s for slices with three batched queries (orders, buyers, items).
    private func renderSellerOrders(_ slices: [OrderFulfillment], on db: any Database) async throws -> [SellerOrderDTO] {
        guard !slices.isEmpty else { return [] }
        let orderIDs = Set(slices.map(\.$order.id))
        let orders = try await Order.query(on: db).filter(\.$id ~~ orderIDs).all()
        let ordersByID = Dictionary(orders.compactMap { o in o.id.map { ($0, o) } }, uniquingKeysWith: { a, _ in a })
        let buyers = try await User.query(on: db).filter(\.$id ~~ Set(orders.compactMap(\.buyerID))).all()
        let buyersByID = Dictionary(buyers.compactMap { u in u.id.map { ($0, u) } }, uniquingKeysWith: { a, _ in a })
        let items = try await OrderItem.query(on: db).filter(\.$order.$id ~~ orderIDs).all()

        return try slices.compactMap { slice in
            let orderID = slice.$order.id
            guard let order = ordersByID[orderID] else { return nil }
            let buyer = order.buyerID.flatMap { buyersByID[$0] }
            let mine = items
                .filter { $0.$order.id == orderID && $0.sellerID == slice.sellerID }
                .sorted { ($0.createdAt ?? .distantPast, $0.title) < ($1.createdAt ?? .distantPast, $1.title) }
            let createdAt = slice.createdAt ?? Date()
            return SellerOrderDTO(
                id: try slice.requireID().wire,
                orderId: orderID.wire,
                buyer: try buyer.map(UserSummaryDTO.init),
                items: mine.map(OrderItemDTO.init),
                subtotalMinor: slice.subtotalMinor,
                currency: slice.currency,
                status: slice.status,
                refundStatus: slice.refundStatus,
                shippingAddress: order.shippingAddress,
                trackingNumber: slice.trackingNumber,
                createdAt: createdAt,
                updatedAt: slice.updatedAt ?? createdAt
            )
        }
    }
}
