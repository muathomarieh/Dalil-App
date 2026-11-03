@testable import App
import Fluent
import XCTVapor

/// Account deletion with open orders, refunds of cancelled paid slices, early webhooks and
/// cursor stability under edits.
final class StoreLifecycleTests: AppTestCase {
    // MARK: - Account deletion (DELETE /me)

    func testDeletingBuyerRestoresUnpaidStockKeepsOrdersForSellersAndRedactsAddress() async throws {
        let seller = try await makeSeller()
        let buyer = try await register(displayName: "Layla")
        let ring = try await createProduct(seller, title: "Ring", priceMinor: 10_000, stock: 5)

        try await setCart(buyer.token, ring.id, 2)
        let paid = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let paidPaid = try await confirmPayment(buyer.token, paid.id)
        XCTAssertEqual(paidPaid.status, .ok, paidPaid.body.string)
        try await setCart(buyer.token, ring.id, 1)
        let unpaid = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let reserved = try await stock(of: ring.id)
        XCTAssertEqual(reserved, 2)

        try await app.test(.DELETE, "v1/me", headers: bearer(buyer.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent, res.body.string)
        })

        let restored = try await stock(of: ring.id)
        XCTAssertEqual(restored, 3, "the unpaid order's unit is back; the paid order keeps its 2")
        let orderCount = try await count("orders")
        XCTAssertEqual(orderCount, 2, "orders outlive the buyer")
        let unpaidRow = try await Order.find(UUID(uuidString: unpaid.id), on: app.db)
        XCTAssertEqual(unpaidRow?.status, .cancelled)
        XCTAssertNil(unpaidRow?.buyerID)

        // The seller still sees the paid order, without the buyer's personal data.
        let slices = try await get("v1/me/seller/orders?status=paid", token: seller.session.token, as: App.Page<SellerOrderDTO>.self)
        let slice = try XCTUnwrap(slices.items.first)
        XCTAssertEqual(slice.orderId, paid.id)
        XCTAssertNil(slice.buyer, "deleted buyer is omitted")
        XCTAssertEqual(slice.items.map(\.quantity), [2])
        let address = try XCTUnwrap(slice.shippingAddress)
        XCTAssertEqual(address, Address(fullName: "", phone: "", line1: "", line2: nil, city: "Amman", country: "JO", postalCode: nil))
        let raw = try await app.testable().sendRequest(.GET, "v1/me/seller/orders", headers: bearer(seller.session.token))
        XCTAssertFalse(raw.body.string.contains("\"buyer\""), raw.body.string)

        let stored = try await app.db.sql.raw("SELECT shipping_address::text AS a FROM orders").all()
        for row in stored {
            let json = try row.decode(column: "a", as: String.self)
            for secret in ["Layla Haddad", "+962790000000", "Rainbow", "11181"] {
                XCTAssertFalse(json.contains(secret), "\(secret) retained in \(json)")
            }
        }

        // The seller can still fulfil it.
        let shipped = try await patchSellerOrder(seller.session.token, paid.id, status: "shipped", tracking: "JO1")
        XCTAssertEqual(shipped.status, .ok, shipped.body.string)
    }

    func testDeletingSellerCancelsPaidSlicesWithRefundAndKeepsOrdersForBuyers() async throws {
        let silver = try await makeSeller(storeName: "Silver")
        let mosaic = try await makeSeller(storeName: "Mosaic")
        let buyer = try await register()
        let ring = try await createProduct(silver, title: "Ring", priceMinor: 10_000, stock: 4)
        let tile = try await createProduct(mosaic, title: "Tile", priceMinor: 20_000, stock: 3)

        // Order 1: both sellers. Order 2: silver only.
        try await setCart(buyer.token, ring.id, 1)
        try await setCart(buyer.token, tile.id, 1)
        let mixed = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let mixedPaid = try await confirmPayment(buyer.token, mixed.id)
        XCTAssertEqual(mixedPaid.status, .ok, mixedPaid.body.string)
        try await setCart(buyer.token, ring.id, 1)
        let silverOnly = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        let silverOnlyPaid = try await confirmPayment(buyer.token, silverOnly.id)
        XCTAssertEqual(silverOnlyPaid.status, .ok, silverOnlyPaid.body.string)

        // Disabled provider: refunds are recorded but cannot be paid out.
        app.paymentProvider = DisabledPaymentProvider()
        try await app.test(.DELETE, "v1/me", headers: bearer(silver.session.token), afterResponse: { res async in
            XCTAssertEqual(res.status, .noContent, res.body.string)
        })

        let mixedView = try await get("v1/me/orders/\(mixed.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(mixedView.status, .paid, "mosaic's slice is still live")
        XCTAssertEqual(mixedView.refundPendingMinor, 10_000 + 2_500, "silver's subtotal + its shipping share")
        XCTAssertEqual(mixedView.items.count, 2, "the buyer keeps the full history")
        let silverView = try await get("v1/me/orders/\(silverOnly.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(silverView.status, .cancelled, "cancelled, refund still pending")
        XCTAssertEqual(silverView.refundPendingMinor, 12_500)

        let mosaicSlices = try await get("v1/me/seller/orders", token: mosaic.session.token, as: App.Page<SellerOrderDTO>.self)
        XCTAssertEqual(mosaicSlices.items.map(\.orderId), [mixed.id])
        XCTAssertEqual(mosaicSlices.items.first?.status, .paid)
        let orphaned = try await app.db.sql.raw("SELECT count(*)::int AS n FROM order_fulfillments WHERE seller_id IS NULL").first()
        XCTAssertEqual(try orphaned?.decode(column: "n", as: Int.self), 2)

        // Once a provider can refund, settling marks them refunded and the order aggregates to `refunded`.
        app.paymentProvider = MockPaymentProvider(webhookSecret: app.config.paymentWebhookSecret)
        let required = try await OrderFulfillment.query(on: app.db).filter(\.$refundStatus == .required).all().map { try $0.requireID() }
        await OrderRefunds.settle(required, provider: app.paymentProvider, on: app.db, logger: app.logger)
        let settled = try await get("v1/me/orders/\(silverOnly.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(settled.status, .refunded)
        XCTAssertEqual(settled.refundPendingMinor, 0)
        let mixedSettled = try await get("v1/me/orders/\(mixed.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(mixedSettled.status, .paid)
        XCTAssertEqual(mixedSettled.refundPendingMinor, 0)
    }

    // MARK: - Refunds

    func testSellerCancellingPaidSliceRecordsAndSettlesRefund() async throws {
        let silver = try await makeSeller(storeName: "Silver")
        let mosaic = try await makeSeller(storeName: "Mosaic")
        let buyer = try await register()
        let ring = try await createProduct(silver, title: "Ring", priceMinor: 10_000, stock: 4)
        let tour = try await createProduct(mosaic, kind: "experience", category: "tours", title: "Tour", priceMinor: 30_000)
        try await setCart(buyer.token, ring.id, 1)
        try await setCart(buyer.token, tour.id, 2)
        let order = try await checkout(buyer.token).content.decode(CheckoutResponse.self).order
        XCTAssertEqual(order.refundPendingMinor, 0)
        let orderPaid = try await confirmPayment(buyer.token, order.id)
        XCTAssertEqual(orderPaid.status, .ok, orderPaid.body.string)

        // Disabled provider: the refund stays required and is visible to both sides.
        app.paymentProvider = DisabledPaymentProvider()
        let cancelledTour = try await patchSellerOrder(mosaic.session.token, order.id, status: "cancelled")
        XCTAssertEqual(cancelledTour.status, .ok, cancelledTour.body.string)
        XCTAssertEqual(try cancelledTour.content.decode(SellerOrderDTO.self).refundStatus, .required)
        var view = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .paid)
        XCTAssertEqual(view.refundPendingMinor, 60_000, "experiences never ship: no shipping share")

        // Mock provider refunds immediately (incl. the shipping share of a physical slice).
        app.paymentProvider = MockPaymentProvider(webhookSecret: app.config.paymentWebhookSecret)
        let cancelledRing = try await patchSellerOrder(silver.session.token, order.id, status: "cancelled")
        XCTAssertEqual(cancelledRing.status, .ok, cancelledRing.body.string)
        XCTAssertEqual(try cancelledRing.content.decode(SellerOrderDTO.self).refundStatus, .refunded)
        let ringSlice = try await OrderFulfillment.query(on: app.db).filter(\.$refundStatus == .refunded).first()
        XCTAssertEqual(ringSlice?.refundMinor, 10_000 + 2_500)
        view = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .cancelled, "all slices cancelled, one refund still pending")
        XCTAssertEqual(view.refundPendingMinor, 60_000)

        // Repeating the cancel retries the pending refund; then every slice is refunded.
        let retried = try await patchSellerOrder(mosaic.session.token, order.id, status: "cancelled")
        XCTAssertEqual(try retried.content.decode(SellerOrderDTO.self).refundStatus, .refunded)
        view = try await get("v1/me/orders/\(order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .refunded)
        XCTAssertEqual(view.refundPendingMinor, 0)
        let ringStock = try await stock(of: ring.id)
        XCTAssertEqual(ringStock, 4, "stock restored exactly once")
    }

    func testAggregateWithRefunds() {
        typealias S = OrderStateMachine.Slice
        XCTAssertEqual(OrderStateMachine.aggregate([S(.cancelled, refund: .refunded), S(.cancelled, refund: .refunded)], current: .paid), .refunded)
        XCTAssertEqual(OrderStateMachine.aggregate([S(.cancelled, refund: .refunded), S(.cancelled, refund: .required)], current: .paid), .cancelled)
        XCTAssertEqual(OrderStateMachine.aggregate([S(.cancelled, refund: .refunded), S(.delivered)], current: .paid), .delivered)
        XCTAssertEqual(OrderStateMachine.aggregate([S(.cancelled)], current: .pendingPayment), .pendingPayment)
    }

    // MARK: - Webhooks before the payment reference is stored

    func testWebhookForUnknownReferenceIsRetriedAndAppliedLater() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let item = try await createProduct(seller, stock: 5)
        try await setCart(buyer.token, item.id, 1)
        let created = try await checkout(buyer.token).content.decode(CheckoutResponse.self)
        let orderID = try XCTUnwrap(UUID(uuidString: created.order.id))
        let reference = try XCTUnwrap(created.payment.clientSecret)
        // As if the provider's webhook raced ahead of `UPDATE orders SET payment_reference`.
        try await app.db.sql.raw("UPDATE orders SET payment_reference = NULL WHERE id = \(bind: orderID)").run()

        let event = #"{"id":"evt_early","type":"payment.succeeded","reference":"\#(reference)"}"#
        let early = try await sendMockWebhook(event)
        assertError(early, .conflict, "conflict")
        let events = try await count("payment_events")
        XCTAssertEqual(events, 0, "not recorded, so the redelivery is not swallowed as a duplicate")
        var view = try await get("v1/me/orders/\(created.order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .pendingPayment)

        try await app.db.sql.raw("UPDATE orders SET payment_reference = \(bind: reference) WHERE id = \(bind: orderID)").run()
        let redelivered = try await sendMockWebhook(event)
        XCTAssertEqual(redelivered.status, .ok, redelivered.body.string)
        XCTAssertEqual(try redelivered.content.decode(PaymentWebhooksController.Ack.self).duplicate, false)
        view = try await get("v1/me/orders/\(created.order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .paid)
    }

    func testWebhookResolvesByOrderIDMetadataBeforeTheReferenceExists() async throws {
        let seller = try await makeSeller()
        let buyer = try await register()
        let item = try await createProduct(seller)
        try await setCart(buyer.token, item.id, 1)
        let created = try await checkout(buyer.token).content.decode(CheckoutResponse.self)
        try await app.db.sql.raw("UPDATE orders SET payment_reference = NULL WHERE id = \(bind: UUID(uuidString: created.order.id))").run()

        let event = #"{"id":"evt_meta","type":"payment.succeeded","reference":"unknown","orderId":"\#(created.order.id)"}"#
        let res = try await sendMockWebhook(event)
        XCTAssertEqual(res.status, .ok, res.body.string)
        let view = try await get("v1/me/orders/\(created.order.id)", token: buyer.token, as: OrderDTO.self)
        XCTAssertEqual(view.status, .paid)
    }

    // MARK: - Product cursor

    func testProductCursorIgnoresEditsToTheCursorRowBetweenPages() async throws {
        let seller = try await makeSeller()
        var ids: [Int64: String] = [:]
        for price: Int64 in [1_000, 2_000, 3_000, 4_000, 5_000] {
            ids[price] = try await createProduct(seller, title: "P\(price)", priceMinor: price).id
        }
        func setPrice(_ id: String, _ price: Int64) async throws {
            try await app.db.sql.raw("UPDATE products SET price_minor = \(bind: price) WHERE id = \(bind: UUID(uuidString: id))").run()
        }
        func rest(after cursor: String) async throws -> [Int64] {
            var prices: [Int64] = []
            var next: String? = cursor
            while let current = next {
                let page = try await get("v1/products?sort=priceAsc&limit=2&cursor=\(current)", as: App.Page<ProductDTO>.self)
                prices += page.items.map(\.priceMinor)
                next = page.nextCursor
            }
            return prices
        }

        // Cursor row gets cheaper: re-reading it would restart below 1_000 and repeat rows.
        var first = try await get("v1/products?sort=priceAsc&limit=2", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(first.items.map(\.priceMinor), [1_000, 2_000])
        try await setPrice(try XCTUnwrap(ids[2_000]), 500)
        let afterCheaper = try await rest(after: try XCTUnwrap(first.nextCursor))
        XCTAssertEqual(afterCheaper, [3_000, 4_000, 5_000], "nothing skipped or repeated")

        // Cursor row gets dearer: re-reading it would jump past 3_000…5_000.
        try await setPrice(try XCTUnwrap(ids[2_000]), 2_000)
        first = try await get("v1/products?sort=priceAsc&limit=2", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(first.items.map(\.priceMinor), [1_000, 2_000])
        try await setPrice(try XCTUnwrap(ids[2_000]), 9_000)
        let afterDearer = try await rest(after: try XCTUnwrap(first.nextCursor))
        XCTAssertEqual(Array(afterDearer.prefix(3)), [3_000, 4_000, 5_000], "nothing skipped")

        // Deleted cursor row (newest): the encoded timestamp is exact.
        let newest = try await get("v1/products?sort=newest&limit=2", as: App.Page<ProductDTO>.self)
        let cursorRow = try XCTUnwrap(newest.items.last)
        try await app.db.sql.raw("DELETE FROM products WHERE id = \(bind: UUID(uuidString: cursorRow.id))").run()
        let older = try await get("v1/products?sort=newest&limit=50&cursor=\(try XCTUnwrap(newest.nextCursor))", as: App.Page<ProductDTO>.self)
        XCTAssertEqual(older.items.count, 3)
        XCTAssertTrue(Set(older.items.map(\.id)).isDisjoint(with: newest.items.map(\.id)))
    }

    func testKeysetTimestampIsExact() async throws {
        for micros: Int64 in [0, 1, 1_762_164_900_123_456, -1, -1_000_001] {
            let row = try await app.db.sql.raw("""
                SELECT (extract(epoch FROM \(Keyset.timestamp(micros))) * 1000000)::bigint AS us
                """).first()
            XCTAssertEqual(try row?.decode(column: "us", as: Int64.self), micros)
        }
    }

    // MARK: - Helpers

    private func sendMockWebhook(_ json: String) async throws -> XCTHTTPResponse {
        let body = Data(json.utf8)
        var headers = HTTPHeaders()
        headers.contentType = .json
        headers.add(name: MockPaymentProvider.signatureHeader, value: MockPaymentProvider.sign(body, secret: app.config.paymentWebhookSecret))
        return try await app.testable().sendRequest(.POST, "v1/webhooks/payments/mock", headers: headers, body: ByteBuffer(data: body))
    }
}

final class HexEncodingTests: XCTestCase {
    func testHexEncodedIsLowercaseTwoDigitsPerByte() {
        XCTAssertEqual([UInt8]().hexEncoded, "")
        XCTAssertEqual([0x00, 0x0f, 0xa5, 0xff].hexEncoded, "000fa5ff")
        XCTAssertEqual(Data("abc".utf8).hexEncoded, "616263")
        XCTAssertEqual(
            RefreshTokenService.hash("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        // RFC 4231 test case 2.
        XCTAssertEqual(
            MockPaymentProvider.sign(Data("what do ya want for nothing?".utf8), secret: "Jefe"),
            "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
        )
    }
}
