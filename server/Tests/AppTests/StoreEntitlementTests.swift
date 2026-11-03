@testable import App
import Fluent
import XCTVapor

final class StoreEntitlementTests: AppTestCase {
    private func grant(_ token: String, _ jws: String) async throws -> XCTHTTPResponse {
        var headers = bearer(token)
        headers.contentType = .json
        let body = try JSONEncoder().encode(["signedTransaction": jws])
        return try await app.testable().sendRequest(.POST, "v1/me/entitlements/apple", headers: headers, body: ByteBuffer(data: body))
    }

    func testEntitlementsAreIdempotentAndDriveIsOwned() async throws {
        let premium = try await createDigitalProduct(appStoreProductID: "com.dalil.ar.petra.premium")
        let premiumID = try premium.requireID().wire
        let alice = try await register()
        let bob = try await register()

        let purchase = FakeAppleTransaction(originalTransactionID: "1000001", transactionID: "1000001", productID: "com.dalil.ar.petra.premium")
        for _ in 0..<2 {
            let res = try await grant(alice.token, purchase.encoded())
            XCTAssertEqual(res.status, .ok, res.body.string)
            let granted = try res.content.decode([EntitlementDTO].self)
            XCTAssertEqual(granted.map(\.productId), [premiumID])
            XCTAssertEqual(granted.first?.originalTransactionId, "1000001")
            XCTAssertNil(granted.first?.expiresAt)
        }
        let rows = try await count("entitlements")
        XCTAssertEqual(rows, 1)

        let asAlice = try await get("v1/products/\(premiumID)", token: alice.token, as: ProductDTO.self)
        XCTAssertTrue(asAlice.isOwned)
        let asBob = try await get("v1/products/\(premiumID)", token: bob.token, as: ProductDTO.self)
        XCTAssertFalse(asBob.isOwned)
        let anonymous = try await get("v1/products/\(premiumID)", as: ProductDTO.self)
        XCTAssertFalse(anonymous.isOwned)
        let home = try await get("v1/store/home", token: alice.token, as: StoreHomeDTO.self)
        XCTAssertEqual(home.digital.first?.isOwned, true)

        // Same Apple purchase replayed by another Dalil account.
        assertError(try await grant(bob.token, purchase.encoded()), .conflict, "conflict")
        // appAccountToken binds a purchase to the account that made it.
        var foreign = FakeAppleTransaction(originalTransactionID: "1000002", transactionID: "1000002", productID: "com.dalil.ar.petra.premium")
        foreign.appAccountToken = UUID(uuidString: alice.userID)
        assertError(try await grant(bob.token, foreign.encoded()), .forbidden, "forbidden")
        // Unknown product / malformed JWS.
        let unknown = FakeAppleTransaction(originalTransactionID: "1000003", transactionID: "1000003", productID: "com.dalil.nope")
        assertError(try await grant(bob.token, unknown.encoded()), .unprocessableEntity, "validation_failed")
        assertError(try await grant(bob.token, "garbage"), .unprocessableEntity, "validation_failed")

        let list = try await get("v1/me/entitlements", token: alice.token, as: [EntitlementDTO].self)
        XCTAssertEqual(list.count, 1)
        let bobList = try await get("v1/me/entitlements", token: bob.token, as: [EntitlementDTO].self)
        XCTAssertTrue(bobList.isEmpty)
    }

    func testSubscriptionExpiryRenewalAndRevocation() async throws {
        let pro = try await createDigitalProduct(appStoreProductID: "com.dalil.pro.monthly")
        let proID = try pro.requireID().wire
        let user = try await register()
        let start = Date().addingTimeInterval(-40 * 86_400)

        var expired = FakeAppleTransaction(originalTransactionID: "2000001", transactionID: "2000001", productID: "com.dalil.pro.monthly")
        expired.purchaseDate = start
        expired.expiresDate = start.addingTimeInterval(30 * 86_400)
        let first = try await grant(user.token, expired.encoded())
        XCTAssertEqual(first.status, .ok, first.body.string)
        XCTAssertTrue(try first.content.decode([EntitlementDTO].self).isEmpty, "expired subscription grants nothing")
        let ownedExpired = try await get("v1/products/\(proID)", token: user.token, as: ProductDTO.self).isOwned
        XCTAssertFalse(ownedExpired)

        var renewal = expired
        renewal.transactionID = "2000002"
        renewal.purchaseDate = start.addingTimeInterval(30 * 86_400)
        renewal.expiresDate = Date().addingTimeInterval(20 * 86_400)
        let renewed = try await grant(user.token, renewal.encoded()).content.decode([EntitlementDTO].self)
        XCTAssertEqual(renewed.count, 1)
        XCTAssertNotNil(renewed.first?.expiresAt)
        let ownedRenewed = try await get("v1/products/\(proID)", token: user.token, as: ProductDTO.self).isOwned
        XCTAssertTrue(ownedRenewed)

        // An older transaction re-posted later never rolls the renewal back.
        let stale = try await grant(user.token, expired.encoded()).content.decode([EntitlementDTO].self)
        XCTAssertEqual(stale.count, 1)

        var revoked = renewal
        revoked.revocationDate = Date()
        let afterRevoke = try await grant(user.token, revoked.encoded()).content.decode([EntitlementDTO].self)
        XCTAssertTrue(afterRevoke.isEmpty)
        let rows = try await count("entitlements")
        XCTAssertEqual(rows, 1)
    }

    /// Exercises Apple's real `SignedDataVerifier` (chain, OIDs, signature, bundle, environment)
    /// with a locally minted chain, plus the bundled Apple root.
    func testRealJWSChainValidation() async throws {
        XCTAssertEqual(try AppleRootCertificates.load().count, 1, "bundled Apple Root CA - G3 loads and matches its pin")

        let chain = try TestAppleChain.make()
        let verifier = try AppStoreTransactionVerifier(
            rootCertificates: [chain.rootDER], bundleID: "com.eightbitbiss.Dalil", appAppleID: nil, allowXcode: false, onlineChecks: false
        )
        let payload = TestAppleChain.transactionPayload(productID: "com.dalil.ar.petra.premium", originalTransactionID: "3000001")
        let valid = try chain.sign(payload)
        let verified = try await verifier.verify(signedTransaction: valid)
        XCTAssertEqual(verified.productID, "com.dalil.ar.petra.premium")
        XCTAssertEqual(verified.originalTransactionID, "3000001")
        XCTAssertEqual(verified.environment, "Sandbox")

        func assertRejected(_ jws: String, _ verifier: AppStoreTransactionVerifier, _ message: String) async {
            do {
                _ = try await verifier.verify(signedTransaction: jws)
                XCTFail("Expected rejection: \(message)")
            } catch let error as AppleTransactionVerificationError {
                guard case .invalid = error else { return XCTFail("\(message): \(error)") }
            } catch {
                XCTFail("\(message): \(error)")
            }
        }

        // Tampered payload: swap the product id but keep the original signature.
        var segments = valid.split(separator: ".").map(String.init)
        var tamperedPayload = payload
        tamperedPayload["productId"] = "com.dalil.pro.monthly"
        segments[1] = try JSONSerialization.data(withJSONObject: tamperedPayload).base64URLEncodedString()
        await assertRejected(segments.joined(separator: "."), verifier, "bad signature")

        // Correctly signed, but for another app.
        let wrongBundle = try chain.sign(TestAppleChain.transactionPayload(
            bundleID: "com.someone.else", productID: "com.dalil.ar.petra.premium", originalTransactionID: "3000002"
        ))
        await assertRejected(wrongBundle, verifier, "wrong bundle id")

        // Signed by a chain that does not end at the trusted root (here: the real Apple root).
        let appleRooted = try AppStoreTransactionVerifier(
            rootCertificates: try AppleRootCertificates.load(), bundleID: "com.eightbitbiss.Dalil", appAppleID: nil,
            allowXcode: false, onlineChecks: false
        )
        await assertRejected(valid, appleRooted, "untrusted chain")

        // Production transactions need APPLE_APP_APPLE_ID; unsigned Xcode ones need the dev flag.
        await assertRejected(try chain.sign(TestAppleChain.transactionPayload(
            productID: "x", originalTransactionID: "3000003", environment: "Production"
        )), verifier, "production not accepted without app id")
        await assertRejected(try chain.sign(TestAppleChain.transactionPayload(
            productID: "x", originalTransactionID: "3000004", environment: "Xcode"
        )), verifier, "xcode not accepted")

        // End to end through the endpoint with the real verifier.
        app.appleTransactionVerifier = verifier
        let premium = try await createDigitalProduct(appStoreProductID: "com.dalil.ar.petra.premium")
        let user = try await register()
        let ok = try await grant(user.token, valid)
        XCTAssertEqual(ok.status, .ok, ok.body.string)
        XCTAssertEqual(try ok.content.decode([EntitlementDTO].self).first?.productId, try premium.requireID().wire)
        assertError(try await grant(user.token, wrongBundle), .unprocessableEntity, "validation_failed")
        let stored = try await Entitlement.query(on: app.db).first()
        XCTAssertEqual(stored?.environment, "Sandbox")
    }

    func testProductionConfigFailsFast() throws {
        let base: [String: String] = [
            "DATABASE_URL": "postgres://x@localhost/x", "JWT_SECRET": String(repeating: "s", count: 40),
            "APPLE_BUNDLE_ID": "com.eightbitbiss.Dalil", "GOOGLE_CLIENT_ID": "g", "PUBLIC_BASE_URL": "https://api.dalil.app",
            "PAYMENT_WEBHOOK_SECRET": String(repeating: "w", count: 40), "APPLE_APP_APPLE_ID": "1234567890",
        ]
        func load(_ overrides: [String: String?]) throws -> AppConfig {
            var env = base.mapValues { Optional($0) }
            env.merge(overrides) { _, new in new }
            let previous = Dictionary(uniqueKeysWithValues: env.keys.map { ($0, ProcessInfo.processInfo.environment[$0]) })
            for (key, value) in env {
                if let value { setenv(key, value, 1) } else { unsetenv(key) }
            }
            defer {
                for (key, value) in previous {
                    if let value { setenv(key, value, 1) } else { unsetenv(key) }
                }
            }
            return try AppConfig.load(for: .production, workingDirectory: "/tmp/")
        }
        XCTAssertThrowsError(try load(["PAYMENT_PROVIDER": "mock"]))
        let defaulted = try load(["PAYMENT_PROVIDER": nil, "PAYMENT_WEBHOOK_SECRET": nil])
        XCTAssertEqual(defaulted.paymentProvider, "disabled", "production boots with checkout disabled by default")
        XCTAssertThrowsError(try load(["PAYMENT_PROVIDER": "tap", "PAYMENT_WEBHOOK_SECRET": nil]), "a real provider needs the webhook secret")
        XCTAssertThrowsError(try load(["PAYMENT_PROVIDER": "tap", "APPLE_APP_APPLE_ID": nil]))
        XCTAssertThrowsError(try load(["PAYMENT_PROVIDER": "tap", "APPLE_ALLOW_XCODE_TRANSACTIONS": "true"]))
        let config = try load(["PAYMENT_PROVIDER": "tap"])
        XCTAssertEqual(config.paymentProvider, "tap")
        XCTAssertEqual(config.appleAppAppleID, 1_234_567_890)
        XCTAssertFalse(config.appleAllowXcodeTransactions)
        XCTAssertTrue(config.appleOnlineChecks)
    }
}
