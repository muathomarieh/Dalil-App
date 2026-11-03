import Vapor

enum StoreLimits {
    static let maxStoreName = 80
    static let maxBio = 500
    static let maxCity = 80
    static let maxTitle = 120
    static let maxDescription = 2000
    static let maxImages = 8
    /// 1,000,000.000 JOD — far above any real listing; keeps `price * quantity` well inside Int64.
    static let maxPriceMinor: Int64 = 1_000_000_000
    static let maxStock = 1_000_000
    static let maxCartQuantity = 99
    static let maxIdempotencyKey = 100
    static let maxTrackingNumber = 100
}

/// `PUT /me/seller` — full replacement; omitted optional URLs are cleared.
struct UpsertSellerProfileRequest: Content, Validatable {
    let storeName: String
    let bio: String
    let logoURL: String?
    let coverURL: String?
    let city: String

    static func validations(_ validations: inout Validations) {
        validations.add("storeName", as: String.self, is: .count(1...StoreLimits.maxStoreName))
        validations.add("bio", as: String.self, is: .count(...StoreLimits.maxBio))
        validations.add("city", as: String.self, is: .count(1...StoreLimits.maxCity))
        validations.add("logoURL", as: String.self, is: .count(...2048), required: false)
        validations.add("coverURL", as: String.self, is: .count(...2048), required: false)
    }
}

/// `POST /me/seller/products`.
struct CreateProductRequest: Content, Validatable {
    let kind: ProductKind
    let category: ProductCategory
    let title: String
    let description: String
    let priceMinor: Int64
    let currency: String
    let imageURLs: [String]
    let stock: Int?
    let placeId: UUID?
    let city: String?

    static func validations(_ validations: inout Validations) {
        // Decoded as raw strings first so an unknown value yields 422, not 400.
        validations.add("kind", as: String.self, is: .in(ProductKind.allCases.map(\.rawValue)))
        validations.add("category", as: String.self, is: .in(ProductCategory.allCases.map(\.rawValue)))
        validations.add("title", as: String.self, is: .count(1...StoreLimits.maxTitle))
        validations.add("description", as: String.self, is: .count(...StoreLimits.maxDescription))
        validations.add("priceMinor", as: Int64.self, is: .range(1...StoreLimits.maxPriceMinor))
        validations.add("currency", as: String.self, is: .count(3...3))
        validations.add("imageURLs", as: [String].self, is: .count(...StoreLimits.maxImages))
        validations.add("stock", as: Int.self, is: .range(0...StoreLimits.maxStock), required: false)
        validations.add("city", as: String.self, is: .count(...StoreLimits.maxCity), required: false)
    }
}

/// `PATCH /me/seller/products/:id` — any subset. `stock` and `placeId`/`city` distinguish
/// "absent" (unchanged) from explicit `null` (cleared).
struct UpdateProductRequest: Content, Validatable {
    var kind: ProductKind?
    var category: ProductCategory?
    var title: String?
    var description: String?
    var priceMinor: Int64?
    var currency: String?
    var imageURLs: [String]?
    var stock: Patch<Int> = .absent
    var placeId: Patch<UUID> = .absent
    var city: Patch<String> = .absent
    var isActive: Bool?

    enum CodingKeys: String, CodingKey {
        case kind, category, title, description, priceMinor, currency, imageURLs, stock, placeId, city, isActive
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(ProductKind.self, forKey: .kind)
        category = try c.decodeIfPresent(ProductCategory.self, forKey: .category)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        priceMinor = try c.decodeIfPresent(Int64.self, forKey: .priceMinor)
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        imageURLs = try c.decodeIfPresent([String].self, forKey: .imageURLs)
        stock = try Patch(c, .stock)
        placeId = try Patch(c, .placeId)
        city = try Patch(c, .city)
        isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive)
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(kind, forKey: .kind)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(title, forKey: .title)
        try c.encodeIfPresent(description, forKey: .description)
        try c.encodeIfPresent(priceMinor, forKey: .priceMinor)
        try c.encodeIfPresent(currency, forKey: .currency)
        try c.encodeIfPresent(imageURLs, forKey: .imageURLs)
        try stock.encode(into: &c, .stock)
        try placeId.encode(into: &c, .placeId)
        try city.encode(into: &c, .city)
        try c.encodeIfPresent(isActive, forKey: .isActive)
    }

    static func validations(_ validations: inout Validations) {
        validations.add("kind", as: String.self, is: .in(ProductKind.allCases.map(\.rawValue)), required: false)
        validations.add("category", as: String.self, is: .in(ProductCategory.allCases.map(\.rawValue)), required: false)
        validations.add("title", as: String.self, is: .count(1...StoreLimits.maxTitle), required: false)
        validations.add("description", as: String.self, is: .count(...StoreLimits.maxDescription), required: false)
        validations.add("priceMinor", as: Int64.self, is: .range(1...StoreLimits.maxPriceMinor), required: false)
        validations.add("currency", as: String.self, is: .count(3...3), required: false)
        validations.add("imageURLs", as: [String].self, is: .count(...StoreLimits.maxImages), required: false)
    }
}

/// A PATCH field that distinguishes "not sent" from "sent as null".
enum Patch<Value: Codable & Sendable>: Sendable {
    case absent
    case null
    case value(Value)

    init<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) throws {
        if !container.contains(key) {
            self = .absent
        } else if try container.decodeNil(forKey: key) {
            self = .null
        } else {
            self = .value(try container.decode(Value.self, forKey: key))
        }
    }

    func encode<K: CodingKey>(into container: inout KeyedEncodingContainer<K>, _ key: K) throws {
        switch self {
        case .absent: break
        case .null: try container.encodeNil(forKey: key)
        case .value(let value): try container.encode(value, forKey: key)
        }
    }

    /// Applies the patch to an optional current value.
    func applied(to current: Value?) -> Value? {
        switch self {
        case .absent: current
        case .null: nil
        case .value(let value): value
        }
    }
}

/// `PUT /me/cart/items/:productId`.
struct SetCartQuantityRequest: Content, Validatable {
    let quantity: Int

    static func validations(_ validations: inout Validations) {
        validations.add("quantity", as: Int.self, is: .range(0...StoreLimits.maxCartQuantity))
    }
}

/// `POST /me/orders`.
struct CheckoutRequest: Content, Validatable {
    let shippingAddress: Address?
    let idempotencyKey: String

    static func validations(_ validations: inout Validations) {
        validations.add("idempotencyKey", as: String.self, is: .count(1...StoreLimits.maxIdempotencyKey))
    }
}

/// `POST /me/orders/:id/confirm-payment`.
struct ConfirmPaymentRequest: Content {
    let providerReference: String?
}

/// `PATCH /me/seller/orders/:orderId`.
struct UpdateSellerOrderRequest: Content, Validatable {
    let status: OrderStatus
    let trackingNumber: String?

    static func validations(_ validations: inout Validations) {
        validations.add("status", as: String.self, is: .in(["shipped", "delivered", "cancelled"]))
        validations.add("trackingNumber", as: String.self, is: .count(...StoreLimits.maxTrackingNumber), required: false)
    }
}

/// `POST /me/entitlements/apple`.
struct AppleEntitlementRequest: Content, Validatable {
    let signedTransaction: String

    static func validations(_ validations: inout Validations) {
        // Real StoreKit JWS are ~4–6 KB (three-certificate x5c chain).
        validations.add("signedTransaction", as: String.self, is: .count(1...32_768))
    }
}
