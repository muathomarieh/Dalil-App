import Fluent
import FluentSQL
import Vapor

/// Turns product / seller rows into DTOs with one query per relation (no N+1):
/// sellers for `seller`, entitlements for `isOwned`, active product counts for `productCount`.
struct ProductCatalog {
    let db: any Database

    func render(_ products: [Product], viewer: UUID?) async throws -> [ProductDTO] {
        guard !products.isEmpty else { return [] }

        let sellerIDs = Set(products.compactMap(\.sellerID))
        var sellers: [UUID: SellerProfile] = [:]
        if !sellerIDs.isEmpty {
            for seller in try await SellerProfile.query(on: db).filter(\.$id ~~ sellerIDs).all() {
                if let id = seller.id { sellers[id] = seller }
            }
        }

        var owned: Set<UUID> = []
        let digitalIDs = products.filter { $0.kind == .digital }.compactMap(\.id)
        if let viewer, !digitalIDs.isEmpty {
            owned = try await Self.ownedProductIDs(userID: viewer, among: digitalIDs, on: db)
        }

        return try products.map { product in
            let id = try product.requireID()
            return try ProductDTO(
                product,
                seller: product.sellerID.flatMap { sellers[$0] },
                isOwned: product.kind == .digital && owned.contains(id)
            )
        }
    }

    func render(_ product: Product, viewer: UUID?) async throws -> ProductDTO {
        let rendered = try await render([product], viewer: viewer)
        guard let first = rendered.first else { throw APIError.notFound("Product not found.") }
        return first
    }

    func render(_ sellers: [SellerProfile]) async throws -> [SellerProfileDTO] {
        let ids = sellers.compactMap(\.id)
        guard !ids.isEmpty else { return [] }
        let rows = try await db.sql.raw("""
            SELECT seller_id, count(*)::int AS n FROM products
            WHERE is_active AND seller_id IN (\(binds: ids))
            GROUP BY seller_id
            """).all()
        var counts: [UUID: Int] = [:]
        for row in rows {
            counts[try row.decode(column: "seller_id", as: UUID.self)] = try row.decode(column: "n", as: Int.self)
        }
        return try sellers.map { seller in
            try SellerProfileDTO(seller, productCount: counts[try seller.requireID()] ?? 0)
        }
    }

    func render(_ seller: SellerProfile) async throws -> SellerProfileDTO {
        guard let first = try await render([seller]).first else { throw APIError.notFound("Seller not found.") }
        return first
    }

    /// Digital products among `productIDs` the user currently holds an active entitlement for.
    static func ownedProductIDs(userID: UUID, among productIDs: [UUID], on db: any Database) async throws -> Set<UUID> {
        guard !productIDs.isEmpty else { return [] }
        let rows = try await db.sql.raw("""
            SELECT DISTINCT product_id FROM entitlements
            WHERE user_id = \(bind: userID)
              AND product_id IN (\(binds: productIDs))
              AND revoked_at IS NULL
              AND (expires_at IS NULL OR expires_at > now())
            """).all()
        return Set(try rows.map { try $0.decode(column: "product_id", as: UUID.self) })
    }
}

/// `sort=` values of `GET /products`, each with a stable keyset `(key, id)`.
enum ProductSort: String, CaseIterable, Sendable {
    case newest, priceAsc, priceDesc, rating

    var column: String {
        switch self {
        case .newest: "created_at"
        case .priceAsc, .priceDesc: "price_minor"
        case .rating: "rating"
        }
    }

    var isAscending: Bool { self == .priceAsc }

    var direction: DatabaseQuery.Sort.Direction {
        isAscending ? .ascending : .descending
    }
}

/// Opaque cursor for product listings. Encodes the sort it was issued for plus the last row's
/// sort key and id; reusing it with a different `sort` is rejected.
struct ProductCursor: Codable, Sendable, Equatable {
    let s: String
    let id: UUID
    /// `created_at` in microseconds (newest).
    let t: Int64?
    /// `price_minor` (priceAsc / priceDesc).
    let p: Int64?
    /// `rating` (rating).
    let r: Double?

    init(sort: ProductSort, last product: Product) throws {
        self.s = sort.rawValue
        self.id = try product.requireID()
        switch sort {
        case .newest:
            t = Int64(((product.createdAt ?? Date()).timeIntervalSince1970 * 1_000_000).rounded())
            p = nil
            r = nil
        case .priceAsc, .priceDesc:
            t = nil
            p = product.priceMinor
            r = nil
        case .rating:
            t = nil
            p = nil
            r = product.rating
        }
    }

    func encoded() -> String {
        ((try? JSONEncoder().encode(self)) ?? Data()).base64URLEncodedString()
    }

    init(encoded: String, sort: ProductSort) throws {
        guard let data = Data(base64URLEncoded: encoded),
              let cursor = try? JSONDecoder().decode(ProductCursor.self, from: data)
        else {
            throw APIError.badRequest("Invalid cursor.")
        }
        guard cursor.s == sort.rawValue else {
            throw APIError.badRequest("Cursor was issued for sort=\(cursor.s).")
        }
        self = cursor
    }

    /// Keyset predicate. The cursor row's current key is re-read so edits to price/rating between
    /// pages never skip or repeat rows; the encoded key is the fallback if the row is gone.
    func predicate(_ sort: ProductSort) throws -> SQLQueryString {
        let op: SQLQueryString = sort.isAscending ? ">" : "<"
        let column = SQLIdentifier(sort.column)
        let fallback: SQLQueryString
        switch sort {
        case .newest:
            guard let t else { throw APIError.badRequest("Invalid cursor.") }
            fallback = "\(bind: Date(timeIntervalSince1970: Double(t) / 1_000_000))"
        case .priceAsc, .priceDesc:
            guard let p else { throw APIError.badRequest("Invalid cursor.") }
            fallback = "\(bind: p)"
        case .rating:
            guard let r else { throw APIError.badRequest("Invalid cursor.") }
            fallback = "\(bind: r)"
        }
        return """
            (products.\(column), products.id) \(op) (
                COALESCE((SELECT c.\(column) FROM products c WHERE c.id = \(bind: id)), \(fallback)),
                \(bind: id)
            )
            """
    }
}

extension QueryBuilder where Model == Product {
    /// One page of products in `sort` order with a stable keyset cursor.
    func paginate(_ page: PageRequest, cursor rawCursor: String?, sort: ProductSort) async throws -> (items: [Product], nextCursor: String?) {
        if let rawCursor, !rawCursor.isEmpty {
            let cursor = try ProductCursor(encoded: rawCursor, sort: sort)
            filter(.sql(embed: try cursor.predicate(sort)))
        }
        let rows = try await self
            .sort(FieldKey(stringLiteral: sort.column), sort.direction)
            .sort("id", sort.direction)
            .limit(page.limit + 1)
            .all()
        let items = Array(rows.prefix(page.limit))
        guard rows.count > page.limit, let last = items.last else { return (items, nil) }
        return (items, try ProductCursor(sort: sort, last: last).encoded())
    }
}
