@testable import App
import Crypto
import Fluent
import Foundation
import SwiftASN1
import X509
import XCTVapor

/// Fake StoreKit verifier: the "JWS" is the JSON encoding of `FakeAppleTransaction`.
struct FakeAppleTransaction: Codable {
    var originalTransactionID: String
    var transactionID: String
    var productID: String
    var purchaseDate: Date = Date()
    var expiresDate: Date?
    var revocationDate: Date?
    var appAccountToken: UUID?

    func encoded() -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
    }
}

struct FakeAppleVerifier: AppleTransactionVerifier {
    func verify(signedTransaction: String) async throws -> VerifiedAppleTransaction {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let fake = try? decoder.decode(FakeAppleTransaction.self, from: Data(signedTransaction.utf8)) else {
            throw AppleTransactionVerificationError.invalid("FAKE_MALFORMED")
        }
        return VerifiedAppleTransaction(
            originalTransactionID: fake.originalTransactionID,
            transactionID: fake.transactionID,
            bundleID: "com.eightbitbiss.Dalil",
            productID: fake.productID,
            purchaseDate: fake.purchaseDate,
            originalPurchaseDate: fake.purchaseDate,
            expiresDate: fake.expiresDate,
            revocationDate: fake.revocationDate,
            appAccountToken: fake.appAccountToken,
            environment: "Sandbox"
        )
    }
}

/// A throwaway root → intermediate → leaf chain shaped like Apple's (intermediate carries the WWDR
/// OID 1.2.840.113635.100.6.2.1, leaf the receipt-signing OID 1.2.840.113635.100.6.11.1), used to
/// produce StoreKit-style JWS that Apple's real `SignedDataVerifier` validates end to end.
struct TestAppleChain {
    let rootDER: Data
    let x5c: [String]
    let leafKey: P256.Signing.PrivateKey

    static func make() throws -> TestAppleChain {
        let now = Date()
        let rootKey = P256.Signing.PrivateKey()
        let intermediateKey = P256.Signing.PrivateKey()
        let leafKey = P256.Signing.PrivateKey()
        let rootName = try DistinguishedName { CommonName("Dalil Test Root CA") }
        let intermediateName = try DistinguishedName { CommonName("Dalil Test WWDR CA") }
        let leafName = try DistinguishedName { CommonName("Dalil Test StoreKit Signing") }
        let validFrom = now.addingTimeInterval(-86_400)
        let validTo = now.addingTimeInterval(86_400 * 30)
        let marker: ArraySlice<UInt8> = [0x05, 0x00] // ASN.1 NULL, as in Apple's certificates

        let root = try Certificate(
            version: .v3, serialNumber: .init(), publicKey: .init(rootKey.publicKey),
            notValidBefore: validFrom, notValidAfter: validTo,
            issuer: rootName, subject: rootName, signatureAlgorithm: .ecdsaWithSHA256,
            extensions: try Certificate.Extensions {
                Critical(BasicConstraints.isCertificateAuthority(maxPathLength: nil))
                Critical(KeyUsage(keyCertSign: true, cRLSign: true))
            },
            issuerPrivateKey: .init(rootKey)
        )
        let intermediate = try Certificate(
            version: .v3, serialNumber: .init(), publicKey: .init(intermediateKey.publicKey),
            notValidBefore: validFrom, notValidAfter: validTo,
            issuer: rootName, subject: intermediateName, signatureAlgorithm: .ecdsaWithSHA256,
            extensions: try Certificate.Extensions {
                Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
                Critical(KeyUsage(keyCertSign: true, cRLSign: true))
                Certificate.Extension(oid: [1, 2, 840, 113635, 100, 6, 2, 1], critical: false, value: marker)
            },
            issuerPrivateKey: .init(rootKey)
        )
        let leaf = try Certificate(
            version: .v3, serialNumber: .init(), publicKey: .init(leafKey.publicKey),
            notValidBefore: validFrom, notValidAfter: validTo,
            issuer: intermediateName, subject: leafName, signatureAlgorithm: .ecdsaWithSHA256,
            extensions: try Certificate.Extensions {
                Critical(BasicConstraints.notCertificateAuthority)
                Critical(KeyUsage(digitalSignature: true))
                Certificate.Extension(oid: [1, 2, 840, 113635, 100, 6, 11, 1], critical: false, value: marker)
            },
            issuerPrivateKey: .init(intermediateKey)
        )
        let rootDER = try der(root)
        return TestAppleChain(
            rootDER: Data(rootDER),
            x5c: [try der(leaf), try der(intermediate), rootDER].map { Data($0).base64EncodedString() },
            leafKey: leafKey
        )
    }

    private static func der(_ certificate: Certificate) throws -> [UInt8] {
        var serializer = DER.Serializer()
        try serializer.serialize(certificate)
        return serializer.serializedBytes
    }

    /// StoreKit 2 `JWSTransaction` payload (dates in ms since 1970).
    static func transactionPayload(
        bundleID: String = "com.eightbitbiss.Dalil", productID: String, originalTransactionID: String,
        environment: String = "Sandbox", expires: Date? = nil
    ) -> [String: Any] {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var payload: [String: Any] = [
            "transactionId": originalTransactionID,
            "originalTransactionId": originalTransactionID,
            "bundleId": bundleID,
            "productId": productID,
            "purchaseDate": now,
            "originalPurchaseDate": now,
            "signedDate": now,
            "quantity": 1,
            "type": expires == nil ? "Non-Consumable" : "Auto-Renewable Subscription",
            "inAppOwnershipType": "PURCHASED",
            "environment": environment,
        ]
        if let expires { payload["expiresDate"] = Int64(expires.timeIntervalSince1970 * 1000) }
        return payload
    }

    func sign(_ payload: [String: Any]) throws -> String {
        let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "x5c": x5c])
        let body = try JSONSerialization.data(withJSONObject: payload)
        let input = header.base64URLEncodedString() + "." + body.base64URLEncodedString()
        let signature = try leafKey.signature(for: Data(input.utf8))
        return input + "." + signature.rawRepresentation.base64URLEncodedString()
    }
}

// MARK: - Store HTTP helpers

extension AppTestCase {
    struct Seller {
        let session: Session
        let sellerID: String
    }

    func makeSeller(storeName: String = "Test Store") async throws -> Seller {
        let session = try await register(userType: "Business")
        var sellerID: String?
        try await app.test(.PUT, "v1/me/seller", headers: bearer(session.token), beforeRequest: { req in
            try req.content.encode(["storeName": storeName, "bio": "Hand-made in Jordan", "city": "Amman"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            sellerID = try res.content.decode(SellerProfileDTO.self).id
        })
        return Seller(session: session, sellerID: try XCTUnwrap(sellerID))
    }

    func createProduct(
        _ seller: Seller, kind: String = "physical", category: String = "souvenirs", title: String = "Item",
        priceMinor: Int64 = 10_000, currency: String = "JOD", stock: Int? = nil, city: String? = nil
    ) async throws -> ProductDTO {
        var body: [String: AnyEncodable] = [
            "kind": .init(kind), "category": .init(category), "title": .init(title),
            "description": "A thing", "priceMinor": .init(priceMinor), "currency": .init(currency),
            "imageURLs": .init([String]()),
        ]
        if let stock { body["stock"] = .init(stock) }
        if let city { body["city"] = .init(city) }
        var product: ProductDTO?
        try await app.test(.POST, "v1/me/seller/products", headers: bearer(seller.session.token), beforeRequest: { req in
            try req.content.encode(body, as: .json)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created, res.body.string)
            product = try res.content.decode(ProductDTO.self)
        })
        return try XCTUnwrap(product)
    }

    /// Inserts a Dalil digital product directly (they are admin-managed).
    @discardableResult
    func createDigitalProduct(appStoreProductID: String, priceMinor: Int64 = 2_990) async throws -> Product {
        let product = Product()
        product.kind = .digital
        product.category = .arTours
        product.title = "Digital \(appStoreProductID)"
        product.productDescription = ""
        product.priceMinor = priceMinor
        product.currency = "JOD"
        product.imageURLs = []
        product.appStoreProductID = appStoreProductID
        product.rating = 0
        product.reviewCount = 0
        product.isActive = true
        try await product.create(on: app.db)
        return product
    }

    @discardableResult
    func setCart(_ token: String, _ productID: String, _ quantity: Int, expect status: HTTPStatus = .ok) async throws -> CartDTO? {
        var cart: CartDTO?
        try await app.test(.PUT, "v1/me/cart/items/\(productID)", headers: bearer(token), beforeRequest: { req in
            try req.content.encode(["quantity": quantity])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, status, res.body.string)
            if res.status == .ok { cart = try res.content.decode(CartDTO.self) }
        })
        return cart
    }

    static let address = Address(
        fullName: "Layla Haddad", phone: "+962790000000", line1: "Rainbow St 12", line2: nil,
        city: "Amman", country: "jo", postalCode: "11181"
    )

    func checkout(_ token: String, key: String = UUID().uuidString, address: Address? = AppTestCase.address) async throws -> XCTHTTPResponse {
        try await Self.sendCheckout(app: app, token: token, key: key, address: address)
    }

    /// Static so it can run from concurrent child tasks.
    static func sendCheckout(app: Application, token: String, key: String, address: Address?) async throws -> XCTHTTPResponse {
        var headers = HTTPHeaders()
        headers.bearerAuthorization = .init(token: token)
        headers.contentType = .json
        let body = try JSONEncoder().encode(CheckoutRequest(shippingAddress: address, idempotencyKey: key))
        return try await app.testable().sendRequest(.POST, "v1/me/orders", headers: headers, body: ByteBuffer(data: body))
    }

    func confirmPayment(_ token: String, _ orderID: String, reference: String? = nil) async throws -> XCTHTTPResponse {
        var headers = bearer(token)
        headers.contentType = .json
        let body = try JSONEncoder().encode(ConfirmPaymentRequest(providerReference: reference))
        return try await app.testable().sendRequest(.POST, "v1/me/orders/\(orderID)/confirm-payment", headers: headers, body: ByteBuffer(data: body))
    }

    func patchSellerOrder(_ token: String, _ orderID: String, status: String, tracking: String? = nil) async throws -> XCTHTTPResponse {
        var headers = bearer(token)
        headers.contentType = .json
        var body: [String: String] = ["status": status]
        if let tracking { body["trackingNumber"] = tracking }
        return try await app.testable().sendRequest(
            .PATCH, "v1/me/seller/orders/\(orderID)", headers: headers, body: ByteBuffer(data: try JSONEncoder().encode(body))
        )
    }

    func get<T: Decodable>(_ path: String, token: String? = nil, as type: T.Type) async throws -> T {
        let res = try await app.testable().sendRequest(.GET, path, headers: token.map(bearer) ?? [:])
        XCTAssertEqual(res.status, .ok, res.body.string)
        return try res.content.decode(T.self)
    }

    func stock(of productID: String) async throws -> Int? {
        try await Product.find(UUID(uuidString: productID), on: app.db)?.stock
    }
}
