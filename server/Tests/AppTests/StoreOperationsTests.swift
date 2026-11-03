@testable import App
import Fluent
import XCTVapor

/// Seller dashboard stats, unpaid-order expiry and the canonical digital catalog.
final class StoreOperationsTests: AppTestCase {
    func testSellerStats() async throws {
        let seller = try await makeSeller(storeName: "Silver")
        let other = try await makeSeller(storeName: "Other")
        let buyer = try await register()
        let ring = try await createProduct(seller, title: "Ring", priceMinor: 10_000, stock: 5)
        let tour = try await createProduct(seller, kind: "experience", category: "tours", title: "Tour", priceMinor: 30_000)
        let hidden = try await createProduct(seller, title: "Hidden", priceMinor: 1_000)
        let foreign = try await createProduct(other, title: "Foreign", priceMinor: 99_000)
        try await app.test(.DELETE, "v1/me/seller/products/\(hidden.id)", headers: bearer(seller.session.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })

        // Paid order: ring ×2 + tour ×1 for this seller, plus another seller's item.
        try await setCart(buyer.token, ring.id, 2)
        try await setCart(buyer.token, tour.id, 1)
        try await setCart(buyer.token, foreign.id, 1)
        let paidOrder = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let confirmed = try await confirmPayment(buyer.token, paidOrder.id)
        XCTAssertEqual(confirmed.status, .ok)
        // Unpaid order: doesn't count as revenue or open work.
        try await setCart(buyer.token, ring.id, 1)
        _ = try await checkout(buyer.token)

        var stats = try await get("v1/me/seller/stats", token: seller.session.token, as: SellerStatsDTO.self)
        XCTAssertEqual(stats, SellerStatsDTO(activeProducts: 2, inactiveProducts: 1, openOrders: 1, revenueThisMonthMinor: 50_000, currency: "JOD"))

        let delivered = try await patchSellerOrder(seller.session.token, paidOrder.id, status: "delivered")
        XCTAssertEqual(delivered.status, .ok)
        stats = try await get("v1/me/seller/stats", token: seller.session.token, as: SellerStatsDTO.self)
        XCTAssertEqual(stats.openOrders, 0)
        XCTAssertEqual(stats.revenueThisMonthMinor, 50_000, "delivered still counts")

        let traveler = try await register()
        try await app.test(.GET, "v1/me/seller/stats", headers: bearer(traveler.token), afterResponse: { res async in
            self.assertError(res, .forbidden, "forbidden")
        })
        let newBusiness = try await register(userType: "Business")
        try await app.test(.GET, "v1/me/seller/stats", headers: bearer(newBusiness.token), afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testAbandonedUnpaidOrdersExpireAndRestoreStock() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let ring = try await createProduct(seller, title: "Ring", stock: 5)

        try await setCart(buyer.token, ring.id, 2)
        let stale = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        try await setCart(buyer.token, ring.id, 1)
        let fresh = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        try await setCart(buyer.token, ring.id, 1)
        let paid = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let confirmed = try await confirmPayment(buyer.token, paid.id)
        XCTAssertEqual(confirmed.status, .ok)
        let reserved = try await stock(of: ring.id)
        XCTAssertEqual(reserved, 1)

        // Age the first and the paid order past the 30-minute timeout.
        for id in [stale.id, paid.id] {
            try await app.db.sql.raw("UPDATE orders SET created_at = now() - interval '31 minutes' WHERE id = \(bind: UUID(uuidString: id))").run()
        }
        await PendingOrderExpiry.sweep(app, timeout: 30 * 60)

        let staleView = try await get("v1/me/orders/\(stale.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(staleView.status, .cancelled)
        let freshView = try await get("v1/me/orders/\(fresh.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(freshView.status, .pendingPayment, "younger than the timeout")
        let paidView = try await get("v1/me/orders/\(paid.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(paidView.status, .paid, "only unpaid orders expire")
        let restored = try await stock(of: ring.id)
        XCTAssertEqual(restored, 3, "the stale order's 2 units are back")

        // Idempotent; paying an expired order is a conflict.
        let again = try await OrderTransitions.expireUnpaid(createdBefore: Date().addingTimeInterval(-30 * 60), on: app.db)
        XCTAssertEqual(again, 0)
        let restoredAgain = try await stock(of: ring.id)
        XCTAssertEqual(restoredAgain, 3)
        assertError(try await confirmPayment(buyer.token, stale.id), .conflict, "conflict")
    }

    func testExpirySkipsOrdersLockedByAnotherTransaction() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let ring = try await createProduct(seller, title: "Ring", stock: 5)
        try await setCart(buyer.token, ring.id, 1)
        let order = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let orderID = try XCTUnwrap(UUID(uuidString: order.id))
        try await app.db.sql.raw("UPDATE orders SET created_at = now() - interval '1 hour' WHERE id = \(bind: orderID)").run()

        // Another instance (or a payment confirmation) holds the row lock: the sweep skips it instead of waiting.
        let app = self.app!
        try await app.db.transaction { tx in
            _ = try await OrderTransitions.lockOrder(orderID, on: tx)
            let expired = try await OrderTransitions.expireUnpaid(createdBefore: Date(), on: app.db)
            XCTAssertEqual(expired, 0)
        }
        let expired = try await OrderTransitions.expireUnpaid(createdBefore: Date(), on: app.db)
        XCTAssertEqual(expired, 1)
    }

    func testDigitalSeedIsTheCanonicalAppStoreCatalog() async throws {
        try await SeedData.seed(on: app.db, includeDemoUsers: false, passwords: app.password.async)
        let digital = try await get("v1/products?kind=digital&limit=50", as: App.Page<ProductDTO>.self).items
        XCTAssertEqual(Set(digital.compactMap(\.appStoreProductId)), [
            "com.dalil.ar.petra.premium", "com.dalil.ar.jerash.premium",
            "com.dalil.guide.amman.food", "com.dalil.guide.wadirum.nightsky",
            "com.dalil.cosmetic.frame.golden", "com.dalil.pro.monthly",
        ])
        XCTAssertTrue(digital.allSatisfy { $0.seller == nil && $0.kind == .digital && $0.currency == "JOD" })
        XCTAssertEqual(digital.first { $0.appStoreProductId == "com.dalil.cosmetic.frame.golden" }?.category, .cosmetics)
    }
}

/// `PAYMENT_PROVIDER=disabled`: everything but paying keeps working.
final class StoreCheckoutDisabledTests: AppTestCase {
    func testDisabledProviderTurnsOffCheckoutOnly() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let ring = try await createProduct(seller, title: "Ring", stock: 3)
        try await setCart(buyer.token, ring.id, 1)
        let pending = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order

        app.paymentProvider = DisabledPaymentProvider()

        let config = try await get("v1/store/config", as: StoreConfigDTO.self)
        XCTAssertEqual(config, StoreConfigDTO(checkoutEnabled: false, paymentProvider: "disabled", currencies: ["EUR", "JOD", "USD"]))

        // Browse, cart, seller hub and entitlements still work.
        _ = try await get("v1/store/home", as: StoreHomeDTO.self)
        let cart = try await setCart(buyer.token, ring.id, 1)
        XCTAssertEqual(cart?.itemCount, 1)
        _ = try await get("v1/me/seller/stats", token: seller.session.token, as: SellerStatsDTO.self)
        _ = try await get("v1/me/entitlements", token: buyer.token, as: [EntitlementDTO].self)

        let refused = try await checkout(buyer.token)
        assertError(refused, .serviceUnavailable, "unavailable")
        XCTAssertTrue(refused.body.string.contains("Checkout is not available yet"), refused.body.string)
        let ringStock = try await stock(of: ring.id)
        XCTAssertEqual(ringStock, 2, "nothing reserved by the refused checkout")
        assertError(try await confirmPayment(buyer.token, pending.id), .serviceUnavailable, "unavailable")

        for provider in ["disabled", "mock"] {
            let res = try await app.testable().sendRequest(.POST, "v1/webhooks/payments/\(provider)", body: ByteBuffer(string: "{}"))
            assertError(res, .notFound, "not_found")
        }
    }

    func testStoreConfigWithMockProvider() async throws {
        let config = try await get("v1/store/config", as: StoreConfigDTO.self)
        XCTAssertTrue(config.checkoutEnabled)
        XCTAssertEqual(config.paymentProvider, "mock")
    }
}
