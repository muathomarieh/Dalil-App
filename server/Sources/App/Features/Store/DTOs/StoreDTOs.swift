import Vapor

/// API.md §7 `SellerSummary`.
struct SellerSummaryDTO: Content {
    let id: String
    let storeName: String
    let logoURL: String?
    let isVerified: Bool

    init(_ seller: SellerProfile) throws {
        self.id = try seller.requireID().wire
        self.storeName = seller.storeName
        self.logoURL = seller.logoURL
        self.isVerified = seller.isVerified
    }
}

/// API.md §7 `SellerProfile`.
struct SellerProfileDTO: Content {
    let id: String
    let userId: String
    let storeName: String
    let bio: String
    let logoURL: String?
    let coverURL: String?
    let city: String
    let rating: Double
    let reviewCount: Int
    let isVerified: Bool
    let productCount: Int
    let createdAt: Date

    init(_ seller: SellerProfile, productCount: Int) throws {
        self.id = try seller.requireID().wire
        self.userId = seller.$user.id.wire
        self.storeName = seller.storeName
        self.bio = seller.bio
        self.logoURL = seller.logoURL
        self.coverURL = seller.coverURL
        self.city = seller.city
        self.rating = seller.rating
        self.reviewCount = seller.reviewCount
        self.isVerified = seller.isVerified
        self.productCount = productCount
        self.createdAt = seller.createdAt ?? Date()
    }
}

/// API.md §7 `Product`.
struct ProductDTO: Content {
    let id: String
    let kind: ProductKind
    let category: ProductCategory
    let title: String
    let description: String
    let priceMinor: Int64
    let currency: String
    let imageURLs: [String]
    let seller: SellerSummaryDTO?
    let stock: Int?
    let appStoreProductId: String?
    let placeId: String?
    let city: String?
    let rating: Double
    let reviewCount: Int
    let isActive: Bool
    let isOwned: Bool
    let createdAt: Date
    let updatedAt: Date

    init(_ product: Product, seller: SellerProfile?, isOwned: Bool) throws {
        let createdAt = product.createdAt ?? Date()
        self.id = try product.requireID().wire
        self.kind = product.kind
        self.category = product.category
        self.title = product.title
        self.description = product.productDescription
        self.priceMinor = product.priceMinor
        self.currency = product.currency
        self.imageURLs = product.imageURLs
        self.seller = try seller.map(SellerSummaryDTO.init)
        self.stock = product.stock
        self.appStoreProductId = product.appStoreProductID
        self.placeId = product.placeID?.wire
        self.city = product.city
        self.rating = product.rating
        self.reviewCount = product.reviewCount
        self.isActive = product.isActive
        self.isOwned = isOwned
        self.createdAt = createdAt
        self.updatedAt = product.updatedAt ?? createdAt
    }
}

/// `GET /store/home`.
struct StoreHomeDTO: Content {
    let featured: [ProductDTO]
    let digital: [ProductDTO]
    let experiences: [ProductDTO]
    let souvenirs: [ProductDTO]
    let topSellers: [SellerProfileDTO]
}

/// API.md §7.4 `OrderItem`.
struct OrderItemDTO: Content {
    /// `nil` only if the product (or seller) was deleted after the purchase.
    let productId: String?
    let title: String
    let imageURL: String?
    let unitPriceMinor: Int64
    let quantity: Int
    let sellerId: String?

    init(_ item: OrderItem) {
        self.productId = item.productID?.wire
        self.title = item.title
        self.imageURL = item.imageURL
        self.unitPriceMinor = item.unitPriceMinor
        self.quantity = item.quantity
        self.sellerId = item.sellerID?.wire
    }
}

/// API.md §7.4 `Order`.
struct OrderDTO: Content {
    let id: String
    let items: [OrderItemDTO]
    let subtotalMinor: Int64
    let shippingMinor: Int64
    let totalMinor: Int64
    let currency: String
    let status: OrderStatus
    let shippingAddress: Address?
    /// Money owed back to the buyer for cancelled paid slices that the provider has not refunded
    /// yet (`refund_status = required`). `0` when nothing is pending.
    let refundPendingMinor: Int64
    let createdAt: Date
    let updatedAt: Date

    /// `order.items` and `order.fulfillments` must be eager-loaded.
    init(_ order: Order) throws {
        let createdAt = order.createdAt ?? Date()
        self.id = try order.requireID().wire
        self.items = order.items
            .sorted { ($0.createdAt ?? .distantPast, $0.title) < ($1.createdAt ?? .distantPast, $1.title) }
            .map(OrderItemDTO.init)
        self.subtotalMinor = order.subtotalMinor
        self.shippingMinor = order.shippingMinor
        self.totalMinor = order.totalMinor
        self.currency = order.currency
        self.status = order.status
        self.shippingAddress = order.shippingAddress
        self.refundPendingMinor = order.fulfillments
            .filter { $0.refundStatus == .required }
            .reduce(0) { $0 + $1.refundMinor }
        self.createdAt = createdAt
        self.updatedAt = order.updatedAt ?? createdAt
    }
}

/// API.md §7.3 `SellerOrder` — one seller's slice of an order. `id` is the slice id; `orderId`
/// is what `PATCH /me/seller/orders/:orderId` takes.
struct SellerOrderDTO: Content {
    let id: String
    let orderId: String
    /// Omitted once the buyer deleted their account (the app shows "Deleted user").
    let buyer: UserSummaryDTO?
    let items: [OrderItemDTO]
    let subtotalMinor: Int64
    let currency: String
    let status: OrderStatus
    /// `none` | `required` (paid slice cancelled, money not returned yet) | `refunded`.
    let refundStatus: RefundStatus
    /// Redacted to `city` + `country` once the buyer deleted their account.
    let shippingAddress: Address?
    let trackingNumber: String?
    let createdAt: Date
    let updatedAt: Date
}

/// `GET /store/config`.
struct StoreConfigDTO: Content, Equatable {
    /// `false` → the app shows "Checkout coming soon"; `POST /me/orders` would answer 503.
    let checkoutEnabled: Bool
    let paymentProvider: String
    /// Currencies sellers may list in.
    let currencies: [String]
}

/// `GET /me/seller/stats` — seller dashboard numbers.
struct SellerStatsDTO: Content, Equatable {
    let activeProducts: Int
    let inactiveProducts: Int
    /// Slices that still need the seller (`paid` or `shipped`).
    let openOrders: Int
    let revenueThisMonthMinor: Int64
    let currency: String
}

/// API.md §7.4 `Payment`.
struct PaymentDTO: Content, Equatable {
    enum Status: String, Codable, Sendable {
        case requiresAction, succeeded, failed
    }

    let provider: String
    let status: Status
    let clientSecret: String?
    let redirectURL: String?
}

struct CheckoutResponse: Content {
    let order: OrderDTO
    let payment: PaymentDTO
}

/// API.md §7.4 `CartItem` / `Cart`.
struct CartItemDTO: Content {
    let product: ProductDTO
    let quantity: Int
}

struct CartDTO: Content {
    let items: [CartItemDTO]
    let subtotalMinor: Int64
    let currency: String
    let itemCount: Int
}

/// API.md §7.5 `Entitlement`.
struct EntitlementDTO: Content {
    let productId: String
    let appStoreProductId: String
    let originalTransactionId: String
    let purchasedAt: Date
    let expiresAt: Date?

    init(_ entitlement: Entitlement) {
        self.productId = entitlement.productID.wire
        self.appStoreProductId = entitlement.appStoreProductID
        self.originalTransactionId = entitlement.originalTransactionID
        self.purchasedAt = entitlement.purchasedAt
        self.expiresAt = entitlement.expiresAt
    }
}
