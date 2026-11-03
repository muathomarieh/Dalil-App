import Fluent
import FluentSQL
import Vapor

/// API.md §7.2 — public browse; a valid token (optional) personalises `isOwned`.
struct StoreBrowseController: RouteCollection {
    static let homeSectionLimit = 10

    func boot(routes: any RoutesBuilder) throws {
        let open = routes.grouped(OptionalAuthentication())
        open.get("store", "home", use: home)
        open.get("store", "config", use: storeConfig)
        open.get("products", use: list)
        open.get("products", ":productID", use: show)
        open.get("sellers", ":sellerID", use: seller)
    }

    /// What the client may offer: checkout is off while `PAYMENT_PROVIDER=disabled`.
    @Sendable
    func storeConfig(req: Request) async throws -> StoreConfigDTO {
        let provider = req.application.paymentProvider
        return StoreConfigDTO(
            checkoutEnabled: provider.acceptsPayments,
            paymentProvider: provider.id,
            currencies: StorePolicy.supportedCurrencies
        )
    }

    @Sendable
    func home(req: Request) async throws -> StoreHomeDTO {
        let viewer = req.auth.get(AuthPrincipal.self)?.userID
        let catalog = ProductCatalog(db: req.db)
        let limit = Self.homeSectionLimit

        func active() -> QueryBuilder<Product> {
            Product.query(on: req.db).filter(\.$isActive == true)
        }
        let featured = try await active()
            .filter(\.$kind != .digital)
            .sort(.sql(unsafeRaw: "(rating * review_count) DESC"))
            .sort(\.$id, .descending)
            .limit(limit).all()
        let digital = try await active()
            .filter(\.$kind == .digital)
            .sort(\.$priceMinor, .ascending).sort(\.$id, .ascending)
            .limit(limit).all()
        let experiences = try await active()
            .filter(\.$kind == .experience)
            .sort(\.$createdAt, .descending).sort(\.$id, .descending)
            .limit(limit).all()
        let souvenirs = try await active()
            .filter(\.$kind == .physical)
            .filter(\.$category ~~ [.souvenirs, .crafts])
            .sort(\.$createdAt, .descending).sort(\.$id, .descending)
            .limit(limit).all()
        let topSellers = try await SellerProfile.query(on: req.db)
            .sort(.sql(unsafeRaw: "(rating * review_count) DESC"))
            .sort(\.$id, .descending)
            .limit(limit).all()

        // Render together so sellers / entitlements are fetched once.
        let all = featured + digital + experiences + souvenirs
        let rendered = try await catalog.render(all, viewer: viewer)
        var offset = 0
        func take(_ count: Int) -> [ProductDTO] {
            defer { offset += count }
            return Array(rendered[offset..<(offset + count)])
        }
        return StoreHomeDTO(
            featured: take(featured.count),
            digital: take(digital.count),
            experiences: take(experiences.count),
            souvenirs: take(souvenirs.count),
            topSellers: try await catalog.render(topSellers)
        )
    }

    @Sendable
    func list(req: Request) async throws -> Page<ProductDTO> {
        let limit = (try? req.query.get(Int.self, at: "limit")) ?? 20
        let page = PageRequest(limit: limit, cursor: nil)
        let query = Product.query(on: req.db).filter(\.$isActive == true)

        if let raw = nonEmptyQuery(req, "kind") {
            guard let kind = ProductKind(rawValue: raw) else { throw APIError.badRequest("Unknown kind '\(raw)'.") }
            query.filter(\.$kind == kind)
        }
        if let raw = nonEmptyQuery(req, "category") {
            guard let category = ProductCategory(rawValue: raw) else { throw APIError.badRequest("Unknown category '\(raw)'.") }
            query.filter(\.$category == category)
        }
        if let raw = nonEmptyQuery(req, "sellerId") {
            guard let sellerID = UUID(uuidString: raw) else { throw APIError.badRequest("sellerId must be a UUID.") }
            query.filter(\.$sellerID == sellerID)
        }
        if let city = nonEmptyQuery(req, "city") {
            query.filter(.sql(embed: "lower(\(ident: Product.schema).\(ident: "city")) = lower(\(bind: city))"))
        }
        if let q = nonEmptyQuery(req, "q"), let tsquery = PlaceSearchQuery.tsquery(from: q) {
            query.filter(.sql(embed: "\(ident: Product.schema).\(ident: "search_vector") @@ to_tsquery('simple', \(bind: tsquery))"))
        }
        let sortRaw = nonEmptyQuery(req, "sort") ?? ProductSort.newest.rawValue
        guard let sort = ProductSort(rawValue: sortRaw) else {
            throw APIError.badRequest("sort must be one of \(ProductSort.allCases.map(\.rawValue).joined(separator: ", ")).")
        }

        let result = try await query.paginate(page, cursor: req.query[String.self, at: "cursor"], sort: sort)
        let items = try await ProductCatalog(db: req.db).render(result.items, viewer: req.auth.get(AuthPrincipal.self)?.userID)
        return Page(items: items, nextCursor: result.nextCursor)
    }

    /// Inactive products are still returned (with `isActive: false`) so carts and order history
    /// can show "no longer available"; listings only ever contain active products.
    @Sendable
    func show(req: Request) async throws -> ProductDTO {
        let id = try req.uuidParameter("productID", notFound: "Product not found.")
        guard let product = try await Product.find(id, on: req.db) else { throw APIError.notFound("Product not found.") }
        return try await ProductCatalog(db: req.db).render(product, viewer: req.auth.get(AuthPrincipal.self)?.userID)
    }

    @Sendable
    func seller(req: Request) async throws -> SellerProfileDTO {
        let id = try req.uuidParameter("sellerID", notFound: "Seller not found.")
        guard let seller = try await SellerProfile.find(id, on: req.db) else { throw APIError.notFound("Seller not found.") }
        return try await ProductCatalog(db: req.db).render(seller)
    }

    private func nonEmptyQuery(_ req: Request, _ key: String) -> String? {
        guard let value = req.query[String.self, at: key]?.trimmingCharacters(in: .whitespaces), !value.isEmpty else {
            return nil
        }
        return value
    }
}
