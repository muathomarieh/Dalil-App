@testable import App
import Fluent
import FluentPostgresDriver
import SQLKit
import XCTVapor

final class StoreCatalogTests: AppTestCase {
    func testSellerEndpointsRequireBusinessAccount() async throws {
        let traveler = try await register(userType: "Traveler")
        try await app.test(.GET, "v1/me/seller", headers: bearer(traveler.token), afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        try await app.test(.PUT, "v1/me/seller", headers: bearer(traveler.token), beforeRequest: { req in
            try req.content.encode(["storeName": "Nope", "bio": "", "city": "Amman"])
        }, afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        try await app.test(.GET, "v1/me/seller/orders", headers: bearer(traveler.token), afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        try await app.test(.GET, "v1/me/seller", afterResponse: { res async in
            self.assertError(res, .unauthorized, "unauthorized")
        })

        let business = try await register(userType: "Business")
        try await app.test(.GET, "v1/me/seller", headers: bearer(business.token), afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
        try await app.test(.POST, "v1/me/seller/products", headers: bearer(business.token), beforeRequest: { req in
            try req.content.encode(["kind": "physical"])
        }, afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })

        let seller = try await makeSeller(storeName: "Silver Co")
        _ = try await createProduct(seller)
        let profile = try await get("v1/me/seller", token: seller.session.token, as: SellerProfileDTO.self)
        XCTAssertEqual(profile.storeName, "Silver Co")
        XCTAssertEqual(profile.productCount, 1)
        XCTAssertEqual(profile.userId, seller.session.userID)
        let publicProfile = try await get("v1/sellers/\(seller.sellerID)", as: SellerProfileDTO.self)
        XCTAssertEqual(publicProfile.id, seller.sellerID)

        // PUT updates in place (one profile per user).
        try await app.test(.PUT, "v1/me/seller", headers: bearer(seller.session.token), beforeRequest: { req in
            try req.content.encode(["storeName": "Silver Co 2", "bio": "x", "city": "Petra"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            XCTAssertEqual(try res.content.decode(SellerProfileDTO.self).id, seller.sellerID)
        })
        let profiles = try await count("seller_profiles")
        XCTAssertEqual(profiles, 1, "only `seller` created a profile; PUT updated it in place")
    }

    func testOwnershipAndSoftDelete() async throws {
        let owner = try await makeSeller()
        let other = try await makeSeller()
        let product = try await createProduct(owner, title: "Ring", stock: 3)
        XCTAssertEqual(product.seller?.id, owner.sellerID)
        XCTAssertNil(product.appStoreProductId)

        try await app.test(.PATCH, "v1/me/seller/products/\(product.id)", headers: bearer(other.session.token), beforeRequest: { req in
            try req.content.encode(["title": "Stolen"])
        }, afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        try await app.test(.DELETE, "v1/me/seller/products/\(product.id)", headers: bearer(other.session.token), afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })

        // Explicit null clears stock (unlimited); absent fields stay unchanged.
        try await app.test(.PATCH, "v1/me/seller/products/\(product.id)", headers: bearer(owner.session.token), beforeRequest: { req in
            req.headers.contentType = .json
            req.body = ByteBuffer(string: #"{"title":"Silver Ring","stock":null}"#)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            let updated = try res.content.decode(ProductDTO.self)
            XCTAssertEqual(updated.title, "Silver Ring")
            XCTAssertNil(updated.stock)
            XCTAssertEqual(updated.priceMinor, product.priceMinor)
        })

        try await app.test(.DELETE, "v1/me/seller/products/\(product.id)", headers: bearer(owner.session.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })
        let listed = try await get("v1/products", as: App.Page<ProductDTO>.self)
        XCTAssertTrue(listed.items.isEmpty)
        let detail = try await get("v1/products/\(product.id)", as: ProductDTO.self)
        XCTAssertFalse(detail.isActive)
        let mine = try await get("v1/me/seller/products", token: owner.session.token, as: App.Page<ProductDTO>.self)
        XCTAssertEqual(mine.items.map(\.id), [product.id])
        let remaining = try await count("products")
        XCTAssertEqual(remaining, 1, "soft delete keeps the row")
    }

    func testDigitalAndKindRulesAreEnforced() async throws {
        let seller = try await makeSeller()
        let token = seller.session.token
        let invalid: [[String: AnyEncodable]] = [
            ["kind": "digital", "category": "arTours"],
            ["kind": "physical", "category": "arTours"],
            ["kind": "physical", "category": "subscription"],
            ["kind": "experience", "category": "tours", "stock": .init(5)],
            ["kind": "physical", "category": "crafts", "currency": "XYZ"],
            ["kind": "physical", "category": "crafts", "priceMinor": .init(0)],
            ["kind": "physical", "category": "crafts", "imageURLs": .init(["https://evil.example.com/a.jpg"])],
            ["kind": "spaceship", "category": "crafts"],
        ]
        for overrides in invalid {
            var body: [String: AnyEncodable] = [
                "title": "X", "description": "", "priceMinor": .init(Int64(1000)), "currency": "JOD",
                "imageURLs": .init([String]()),
            ]
            body.merge(overrides) { _, new in new }
            try await app.test(.POST, "v1/me/seller/products", headers: bearer(token), beforeRequest: { req in
                try req.content.encode(body, as: .json)
            }, afterResponse: { res async in
                self.assertError(res, .unprocessableEntity, "validation_failed")
            })
        }

        let product = try await createProduct(seller)
        try await app.test(.PATCH, "v1/me/seller/products/\(product.id)", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(["kind": "digital"])
        }, afterResponse: { res async in
            self.assertError(res, .unprocessableEntity, "validation_failed")
        })

        // The database itself refuses seller-owned digital items and IAP-sold physical ones.
        let sql = try app.db.sql
        let sellerID = try XCTUnwrap(UUID(uuidString: seller.sellerID))
        let insert: (String, UUID?, String?) -> SQLQueryString = { kind, seller, iap in
            """
            INSERT INTO products (id, kind, category, seller_id, title, price_minor, currency, app_store_product_id, created_at)
            VALUES (\(bind: UUID()), \(unsafeRaw: "'\(kind)'"), 'crafts', \(bind: seller), 'x', 100, 'JOD', \(bind: iap), now())
            """
        }
        for (kind, seller, iap) in [("digital", sellerID, "com.x"), ("digital", nil, nil), ("physical", nil, nil), ("physical", sellerID, "com.y")] as [(String, UUID?, String?)] {
            do {
                try await sql.raw(insert(kind, seller, iap)).run()
                XCTFail("CHECK constraint should reject \(kind) seller=\(String(describing: seller)) iap=\(String(describing: iap))")
            } catch let error as PSQLError {
                XCTAssertTrue(error.isCheckViolation, String(reflecting: error))
            }
        }
        try await sql.raw(insert("digital", nil, "com.ok")).run()
    }

    func testBrowseFiltersSortsAndStablePagination() async throws {
        let a = try await makeSeller()
        let b = try await makeSeller()
        let prices: [Int64] = [5_000, 1_000, 5_000, 3_000, 9_000, 1_000, 7_000]
        var ids: [String] = []
        for (index, price) in prices.enumerated() {
            let seller = index.isMultiple(of: 2) ? a : b
            let product = try await createProduct(
                seller, kind: index == 3 ? "experience" : "physical", category: index == 3 ? "tours" : "crafts",
                title: index == 4 ? "Petra silver bowl" : "Item \(index)", priceMinor: price,
                city: index == 5 ? "Madaba" : "Amman"
            )
            ids.append(product.id)
        }
        // Give ratings with ties to exercise the id tie-breaker.
        let ratings: [Double] = [4.5, 4.9, 4.5, 3.0, 4.9, 4.5, 2.0]
        for (id, rating) in zip(ids, ratings) {
            try await app.db.sql.raw("UPDATE products SET rating = \(bind: rating) WHERE id = \(bind: UUID(uuidString: id))").run()
        }
        try await createDigitalProduct(appStoreProductID: "com.dalil.test.digital", priceMinor: 500)

        func collect(_ sort: String) async throws -> [ProductDTO] {
            var all: [ProductDTO] = []
            var cursor: String?
            repeat {
                let path = "v1/products?kind=physical&sort=\(sort)&limit=2" + (cursor.map { "&cursor=\($0)" } ?? "")
                let page = try await get(path, as: App.Page<ProductDTO>.self)
                XCTAssertLessThanOrEqual(page.items.count, 2)
                all += page.items
                cursor = page.nextCursor
            } while cursor != nil
            return all
        }

        let physicalIDs = Set(ids.enumerated().filter { $0.offset != 3 }.map(\.element))
        for sort in ["newest", "priceAsc", "priceDesc", "rating"] {
            let items = try await collect(sort)
            XCTAssertEqual(items.count, physicalIDs.count, sort)
            XCTAssertEqual(Set(items.map(\.id)), physicalIDs, "no duplicates or gaps for \(sort)")
            switch sort {
            case "priceAsc": XCTAssertEqual(items.map(\.priceMinor), items.map(\.priceMinor).sorted())
            case "priceDesc": XCTAssertEqual(items.map(\.priceMinor), items.map(\.priceMinor).sorted(by: >))
            case "rating": XCTAssertEqual(items.map(\.rating), items.map(\.rating).sorted(by: >))
            default: XCTAssertEqual(items.map(\.createdAt), items.map(\.createdAt).sorted(by: >))
            }
        }

        let first = try await get("v1/products?sort=priceAsc&limit=2", as: App.Page<ProductDTO>.self)
        try await app.test(.GET, "v1/products?sort=rating&cursor=\(try XCTUnwrap(first.nextCursor))", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })
        try await app.test(.GET, "v1/products?sort=cheapest", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })

        let bySeller = try await get("v1/products?sellerId=\(b.sellerID)&limit=50", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(bySeller.items.count, 3)
        let experiences = try await get("v1/products?kind=experience", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(experiences.items.map(\.id), [ids[3]])
        let tours = try await get("v1/products?category=tours", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(tours.items.map(\.id), [ids[3]])
        let madaba = try await get("v1/products?city=madaba", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(madaba.items.map(\.id), [ids[5]])
        let search = try await get("v1/products?q=petr", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(search.items.map(\.id), [ids[4]])
        let digital = try await get("v1/products?kind=digital", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(digital.items.count, 1)
        XCTAssertNil(digital.items.first?.seller)
        XCTAssertEqual(digital.items.first?.appStoreProductId, "com.dalil.test.digital")

        let home = try await get("v1/store/home", as: StoreHomeDTO.self)
        XCTAssertEqual(home.digital.count, 1)
        XCTAssertEqual(home.experiences.map(\.id), [ids[3]])
        XCTAssertEqual(home.souvenirs.count, 6, "souvenirs section covers physical souvenirs + crafts")
        XCTAssertEqual(home.topSellers.count, 2)
        XCTAssertFalse(home.featured.contains { $0.kind == .digital })
    }
}
