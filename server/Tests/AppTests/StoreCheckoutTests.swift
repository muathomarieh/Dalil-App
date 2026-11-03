@testable import App
import Fluent
import XCTVapor

final class StoreCheckoutTests: AppTestCase {
    func testCartRules() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let limited = try await createProduct(seller, title: "Limited", priceMinor: 2_000, stock: 2)
        let tour = try await createProduct(seller, kind: "experience", category: "tours", title: "Tour", priceMinor: 30_000)
        let usd = try await createProduct(seller, title: "USD", currency: "USD")
        let digital = try await createDigitalProduct(appStoreProductID: "com.dalil.cart.digital")

        try await setCart(buyer.token, try digital.requireID().wire, 1, expect: .unprocessableEntity)
        try await setCart(buyer.token, limited.id, 3, expect: .unprocessableEntity)
        try await setCart(buyer.token, UUID().wire, 1, expect: .notFound)
        try await setCart(buyer.token, limited.id, 100, expect: .unprocessableEntity)

        try await setCart(buyer.token, limited.id, 2)
        let maybeCart = try await setCart(buyer.token, tour.id, 1)
        let cart = try XCTUnwrap(maybeCart)
        XCTAssertEqual(cart.items.map(\.product.id), [limited.id, tour.id])
        XCTAssertEqual(cart.subtotalMinor, 2 * 2_000 + 30_000)
        XCTAssertEqual(cart.itemCount, 3)
        XCTAssertEqual(cart.currency, "JOD")

        try await setCart(buyer.token, usd.id, 1, expect: .unprocessableEntity) // one currency per cart

        // Quantity updates replace, 0 removes.
        try await setCart(buyer.token, limited.id, 1)
        let maybeAfterRemove = try await setCart(buyer.token, tour.id, 0)
        let afterRemove = try XCTUnwrap(maybeAfterRemove)
        XCTAssertEqual(afterRemove.items.map(\.quantity), [1])

        // Deactivated products can't be added.
        _ = try await app.testable().sendRequest(.DELETE, "v1/me/seller/products/\(tour.id)", headers: bearer(seller.session.token))
        try await setCart(buyer.token, tour.id, 1, expect: .unprocessableEntity)

        try await app.test(.DELETE, "v1/me/cart", headers: bearer(buyer.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent)
        })
        let empty = try await get("v1/me/cart", token: buyer.token, as: CartDTO.self)
        XCTAssertTrue(empty.items.isEmpty)
        XCTAssertEqual(empty.subtotalMinor, 0)
    }

    func testCheckoutSnapshotsReservesStockAndIsIdempotent() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let mug = try await createProduct(seller, title: "Mug", priceMinor: 4_000, stock: 5)
        let tour = try await createProduct(seller, kind: "experience", category: "tours", title: "Tour", priceMinor: 30_000)
        try await setCart(buyer.token, mug.id, 2)
        try await setCart(buyer.token, tour.id, 1)

        let noAddress = try await checkout(buyer.token, address: nil)
        assertError(noAddress, .unprocessableEntity, "validation_failed")
        let mugStockAfterReject = try await stock(of: mug.id)
        XCTAssertEqual(mugStockAfterReject, 5, "rejected checkout must not touch stock")

        let key = "checkout-\(UUID())"
        let first = try await checkout(buyer.token, key: key)
        XCTAssertEqual(first.status, .created, first.body.string)
        let created = try first.content.decode(CheckoutResponse.self)
        XCTAssertEqual(created.order.status, .pendingPayment)
        XCTAssertEqual(created.order.subtotalMinor, 2 * 4_000 + 30_000)
        XCTAssertEqual(created.order.shippingMinor, 2_500, "one seller with physical goods")
        XCTAssertEqual(created.order.totalMinor, created.order.subtotalMinor + 2_500)
        XCTAssertEqual(created.order.shippingAddress?.country, "JO")
        XCTAssertEqual(created.order.items.count, 2)
        XCTAssertEqual(created.payment.provider, "mock")
        XCTAssertEqual(created.payment.status, .requiresAction)
        let mugStock = try await stock(of: mug.id)
        XCTAssertEqual(mugStock, 3)
        let cart = try await get("v1/me/cart", token: buyer.token, as: CartDTO.self)
        XCTAssertTrue(cart.items.isEmpty, "checkout clears the cart")

        // Price changes after checkout never alter the order (snapshot).
        try await app.test(.PATCH, "v1/me/seller/products/\(mug.id)", headers: bearer(seller.session.token), beforeRequest: { req in
            try req.content.encode(["priceMinor": 9_999])
        }, afterResponse: { res async in
            XCTAssertEqual(res.status, .ok, res.body.string)
        })

        let replay = try await checkout(buyer.token, key: key)
        XCTAssertEqual(replay.status, .created, replay.body.string)
        let replayed = try replay.content.decode(CheckoutResponse.self)
        XCTAssertEqual(replayed.order.id, created.order.id)
        XCTAssertEqual(replayed.payment, created.payment)
        XCTAssertEqual(replayed.order.items.first { $0.title == "Mug" }?.unitPriceMinor, 4_000)
        let orders = try await count("orders")
        XCTAssertEqual(orders, 1)
        let mugStockAfterReplay = try await stock(of: mug.id)
        XCTAssertEqual(mugStockAfterReplay, 3)

        let emptyCart = try await checkout(buyer.token)
        assertError(emptyCart, .unprocessableEntity, "validation_failed")

        let list = try await get("v1/me/orders", token: buyer.token, as: App.Page<OrderDTO>.self)
        XCTAssertEqual(list.items.map(\.id), [created.order.id])
        let other = try await register()
        try await app.test(.GET, "v1/me/orders/\(created.order.id)", headers: bearer(other.token), afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testExperienceOnlyCheckoutNeedsNoAddressOrShipping() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let tour = try await createProduct(seller, kind: "experience", category: "tours", priceMinor: 30_000)
        try await setCart(buyer.token, tour.id, 2)
        let res = try await checkout(buyer.token, address: nil)
        XCTAssertEqual(res.status, .created, res.body.string)
        let order = try res.content.decode(CheckoutResponse.self).order
        XCTAssertEqual(order.shippingMinor, 0)
        XCTAssertEqual(order.totalMinor, 60_000)
    }

    func testMixedCurrencyIsRejectedAtCheckout() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let a = try await createProduct(seller, title: "A")
        let b = try await createProduct(seller, title: "B")
        try await setCart(buyer.token, a.id, 1)
        try await setCart(buyer.token, b.id, 1)
        try await app.test(.PATCH, "v1/me/seller/products/\(b.id)", headers: bearer(seller.session.token), beforeRequest: { req in
            try req.content.encode(["currency": "USD"])
        }, afterResponse: { res async in
            XCTAssertEqual(res.status, .ok, res.body.string)
        })
        let res = try await checkout(buyer.token)
        assertError(res, .unprocessableEntity, "validation_failed")
        XCTAssertTrue(res.body.string.contains("currency"), res.body.string)
        let orders = try await count("orders")
        XCTAssertEqual(orders, 0)
    }

    func testConcurrentCheckoutsDoNotOversell() async throws {
        let seller = try await makeSeller()
        let last = try await createProduct(seller, title: "Last one", stock: 1)
        var tokens: [String] = []
        for _ in 0..<4 {
            let buyer = try await register()
            try await setCart(buyer.token, last.id, 1)
            tokens.append(buyer.token)
        }

        let app = self.app!
        let statuses = try await withThrowingTaskGroup(of: HTTPStatus.self) { group in
            for token in tokens {
                group.addTask {
                    try await Self.sendCheckout(app: app, token: token, key: UUID().uuidString, address: AppTestCase.address).status
                }
            }
            var all: [HTTPStatus] = []
            for try await status in group { all.append(status) }
            return all
        }
        XCTAssertEqual(statuses.filter { $0 == .created }.count, 1, "\(statuses)")
        XCTAssertEqual(statuses.filter { $0 == .unprocessableEntity }.count, tokens.count - 1, "\(statuses)")
        let remaining = try await stock(of: last.id)
        XCTAssertEqual(remaining, 0)
        let orders = try await count("orders")
        XCTAssertEqual(orders, 1)
    }

    func testConcurrentDuplicateIdempotencyKeyCreatesOneOrder() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let item = try await createProduct(seller, stock: 10)
        try await setCart(buyer.token, item.id, 2)
        let app = self.app!
        let key = UUID().uuidString
        let ids = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    let res = try await Self.sendCheckout(app: app, token: buyer.token, key: key, address: AppTestCase.address)
                    return try? res.content.decode(CheckoutResponse.self).order.id
                }
            }
            var all: [String?] = []
            for try await id in group { all.append(id) }
            return all
        }
        XCTAssertEqual(Set(ids.compactMap { $0 }).count, 1, "\(ids)")
        let orders = try await count("orders")
        XCTAssertEqual(orders, 1)
        let remaining = try await stock(of: item.id)
        XCTAssertEqual(remaining, 8)
    }

    func testOrderStateMachineAndCancellationRestoresStock() async throws {
        let silver = try await makeSeller(storeName: "Silver")
        let mosaic = try await makeSeller(storeName: "Mosaic")
        let outsider = try await makeSeller(storeName: "Outsider")
        let buyer = try await register()
        let ring = try await createProduct(silver, title: "Ring", priceMinor: 10_000, stock: 4)
        let tile = try await createProduct(mosaic, title: "Tile", priceMinor: 20_000, stock: 3)
        try await setCart(buyer.token, ring.id, 1)
        try await setCart(buyer.token, tile.id, 2)
        let created = try await checkout(buyer.token)
        let order = try created.content.decode(CheckoutResponse.self).order
        XCTAssertEqual(order.shippingMinor, 5_000, "two sellers ship physical goods")

        // Unpaid slices can't be shipped or cancelled by sellers.
        assertError(try await patchSellerOrder(silver.session.token, order.id, status: "shipped"), .conflict, "conflict")
        assertError(try await patchSellerOrder(silver.session.token, order.id, status: "cancelled"), .conflict, "conflict")
        assertError(try await patchSellerOrder(outsider.session.token, order.id, status: "shipped"), .notFound, "not_found")
        assertError(try await patchSellerOrder(silver.session.token, order.id, status: "paid"), .unprocessableEntity, "validation_failed")

        let paid = try await confirmPayment(buyer.token, order.id)
        XCTAssertEqual(paid.status, .ok, paid.body.string)
        XCTAssertEqual(try paid.content.decode(OrderDTO.self).status, .paid)

        let shipped = try await patchSellerOrder(silver.session.token, order.id, status: "shipped", tracking: "JO123")
        XCTAssertEqual(shipped.status, .ok, shipped.body.string)
        let slice = try shipped.content.decode(SellerOrderDTO.self)
        XCTAssertEqual(slice.status, .shipped)
        XCTAssertEqual(slice.trackingNumber, "JO123")
        XCTAssertEqual(slice.orderId, order.id)
        var buyerView = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(buyerView.status, .paid, "mosaic slice still paid")

        let cancelled = try await patchSellerOrder(mosaic.session.token, order.id, status: "cancelled")
        XCTAssertEqual(cancelled.status, .ok, cancelled.body.string)
        let tileStock = try await stock(of: tile.id)
        XCTAssertEqual(tileStock, 3, "cancellation restores the slice's stock")
        let ringStock = try await stock(of: ring.id)
        XCTAssertEqual(ringStock, 3, "other seller's stock untouched")
        // Repeating the cancel is idempotent and never restores twice.
        _ = try await patchSellerOrder(mosaic.session.token, order.id, status: "cancelled")
        let tileStockAgain = try await stock(of: tile.id)
        XCTAssertEqual(tileStockAgain, 3)
        buyerView = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(buyerView.status, .shipped)

        assertError(try await patchSellerOrder(mosaic.session.token, order.id, status: "shipped"), .conflict, "conflict")
        let delivered = try await patchSellerOrder(silver.session.token, order.id, status: "delivered")
        XCTAssertEqual(delivered.status, .ok, delivered.body.string)
        XCTAssertEqual(try delivered.content.decode(SellerOrderDTO.self).trackingNumber, "JO123")
        buyerView = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(buyerView.status, .delivered)
        assertError(try await patchSellerOrder(silver.session.token, order.id, status: "cancelled"), .conflict, "conflict")
    }

    func testSellerOrdersShowOnlyTheirSlice() async throws {
        let silver = try await makeSeller()
        let mosaic = try await makeSeller()
        let idle = try await makeSeller()
        let buyer = try await register(displayName: "Buyer B")
        let ring = try await createProduct(silver, title: "Ring", priceMinor: 10_000)
        let tile = try await createProduct(mosaic, title: "Tile", priceMinor: 20_000)
        try await setCart(buyer.token, ring.id, 1)
        try await setCart(buyer.token, tile.id, 3)
        let order = try (try await checkout(buyer.token)).content.decode(CheckoutResponse.self).order

        let silverOrders = try await get("v1/me/seller/orders", token: silver.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertEqual(silverOrders.items.count, 1)
        let mine = try XCTUnwrap(silverOrders.items.first)
        XCTAssertEqual(mine.orderId, order.id)
        XCTAssertEqual(mine.items.map(\.title), ["Ring"])
        XCTAssertEqual(mine.subtotalMinor, 10_000)
        XCTAssertEqual(mine.buyer?.displayName, "Buyer B")
        XCTAssertEqual(mine.refundStatus, .none)
        XCTAssertEqual(mine.status, .pendingPayment)
        XCTAssertEqual(mine.shippingAddress?.city, "Amman")

        let mosaicOrders = try await get("v1/me/seller/orders", token: mosaic.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertEqual(mosaicOrders.items.first?.items.map(\.quantity), [3])
        XCTAssertEqual(mosaicOrders.items.first?.subtotalMinor, 60_000)
        let idleOrders = try await get("v1/me/seller/orders", token: idle.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertTrue(idleOrders.items.isEmpty)

        let paidFilter = try await get("v1/me/seller/orders?status=paid", token: silver.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertTrue(paidFilter.items.isEmpty)
        _ = try await confirmPayment(buyer.token, order.id)
        let paidAfter = try await get("v1/me/seller/orders?status=paid", token: silver.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertEqual(paidAfter.items.count, 1)
    }

    func testMockConfirmPayment() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let item = try await createProduct(seller)
        try await setCart(buyer.token, item.id, 1)
        let created = try (try await checkout(buyer.token)).content.decode(CheckoutResponse.self)

        let declined = try await confirmPayment(buyer.token, created.order.id, reference: "fail")
        assertError(declined, .paymentRequired, "payment_failed")
        let stranger = try await register()
        assertError(try await confirmPayment(stranger.token, created.order.id), .notFound, "not_found")

        for _ in 0..<2 {
            let res = try await confirmPayment(buyer.token, created.order.id, reference: created.payment.clientSecret)
            XCTAssertEqual(res.status, .ok, res.body.string)
            XCTAssertEqual(try res.content.decode(OrderDTO.self).status, .paid)
        }
        let order = try await Order.find(UUID(uuidString: created.order.id), on: app.db)
        XCTAssertNotNil(order?.paidAt)
    }

    func testWebhookSignatureAndIdempotency() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let item = try await createProduct(seller, stock: 5)
        try await setCart(buyer.token, item.id, 2)
        let failing = try (try await checkout(buyer.token)).content.decode(CheckoutResponse.self)
        try await setCart(buyer.token, item.id, 1)
        let succeeding = try (try await checkout(buyer.token)).content.decode(CheckoutResponse.self)
        let stockBefore = try await stock(of: item.id)
        XCTAssertEqual(stockBefore, 2)

        func send(_ json: String, signature: String? = nil, provider: String = "mock") async throws -> XCTHTTPResponse {
            let body = Data(json.utf8)
            var headers = HTTPHeaders()
            headers.contentType = .json
            headers.add(name: MockPaymentProvider.signatureHeader, value: signature ?? MockPaymentProvider.sign(body, secret: app.config.paymentWebhookSecret))
            return try await app.testable().sendRequest(.POST, "v1/webhooks/payments/\(provider)", headers: headers, body: ByteBuffer(data: body))
        }

        let failedEvent = #"{"id":"evt_1","type":"payment.failed","reference":"\#(try XCTUnwrap(failing.payment.clientSecret))"}"#
        assertError(try await send(failedEvent, signature: "deadbeef"), .unauthorized, "unauthorized")
        assertError(try await send(failedEvent, provider: "tap"), .notFound, "not_found")
        let unchanged = try await stock(of: item.id)
        XCTAssertEqual(unchanged, 2)

        for attempt in 0..<2 {
            let res = try await send(failedEvent)
            XCTAssertEqual(res.status, .ok, res.body.string)
            XCTAssertEqual(try res.content.decode(PaymentWebhooksController.Ack.self).duplicate, attempt == 1)
        }
        let restored = try await stock(of: item.id)
        XCTAssertEqual(restored, 4, "failed payment cancels the order and restores stock exactly once")
        let cancelled = try await get("v1/me/orders/\(failing.order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(cancelled.status, .cancelled)
        assertError(try await confirmPayment(buyer.token, failing.order.id), .conflict, "conflict")

        let paidEvent = #"{"id":"evt_2","type":"payment.succeeded","reference":"\#(try XCTUnwrap(succeeding.payment.clientSecret))"}"#
        for _ in 0..<2 {
            let status = try await send(paidEvent).status
            XCTAssertEqual(status, .ok)
        }
        let paid = try await get("v1/me/orders/\(succeeding.order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(paid.status, .paid)
        let events = try await count("payment_events")
        XCTAssertEqual(events, 2)
    }

    func testPaymentProviderSelection() throws {
        XCTAssertThrowsError(try PaymentProviders.make("tap", config: app.config))
        XCTAssertEqual(try PaymentProviders.make("mock", config: app.config).id, "mock")
        XCTAssertFalse(try PaymentProviders.make("disabled", config: app.config).acceptsPayments)
    }
}
