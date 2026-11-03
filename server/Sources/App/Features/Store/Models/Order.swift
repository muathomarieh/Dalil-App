import Fluent
import Vapor

/// API.md §7.4 `Address`. Stored as `jsonb` on the order (a snapshot, not a reusable address book).
struct Address: Content, Equatable {
    var fullName: String
    var phone: String
    var line1: String
    var line2: String?
    var city: String
    var country: String
    var postalCode: String?

    /// What an order keeps after its buyer deleted their account: only `city` and `country`;
    /// `fullName`, `phone`, `line1` become empty strings, `line2` / `postalCode` are dropped.
    var redacted: Address {
        Address(fullName: "", phone: "", line1: "", line2: nil, city: city, country: country, postalCode: nil)
    }
}

/// A buyer's checkout. Money columns are snapshots taken inside the checkout transaction.
final class Order: Model, KeysetPaginatable, @unchecked Sendable {
    static let schema = "orders"

    @ID(key: .id) var id: UUID?
    /// `nil` once the buyer deleted their account (the order stays for the sellers, address redacted).
    @OptionalField(key: "buyer_id") var buyerID: UUID?
    /// Aggregate of the per-seller fulfillments once paid (see `OrderStateMachine.aggregate`).
    @Enum(key: "status") var status: OrderStatus
    @Field(key: "subtotal_minor") var subtotalMinor: Int64
    @Field(key: "shipping_minor") var shippingMinor: Int64
    @Field(key: "total_minor") var totalMinor: Int64
    @Field(key: "currency") var currency: String
    @OptionalField(key: "shipping_address") var shippingAddress: Address?
    @Field(key: "idempotency_key") var idempotencyKey: String
    @Field(key: "payment_provider") var paymentProvider: String
    @OptionalField(key: "payment_reference") var paymentReference: String?
    @OptionalField(key: "paid_at") var paidAt: Date?
    @Children(for: \.$order) var items: [OrderItem]
    @Children(for: \.$order) var fulfillments: [OrderFulfillment]
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}

/// One purchased line, snapshotted at checkout so later product edits never change history.
final class OrderItem: Model, @unchecked Sendable {
    static let schema = "order_items"

    @ID(key: .id) var id: UUID?
    @Parent(key: "order_id") var order: Order
    /// `nil` only after the product row was hard-deleted (seller account deletion).
    @OptionalField(key: "product_id") var productID: UUID?
    /// `nil` only after the seller profile was deleted.
    @OptionalField(key: "seller_id") var sellerID: UUID?
    @Enum(key: "kind") var kind: ProductKind
    @Field(key: "title") var title: String
    @OptionalField(key: "image_url") var imageURL: String?
    @Field(key: "unit_price_minor") var unitPriceMinor: Int64
    @Field(key: "quantity") var quantity: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}
}

/// The slice of an order that belongs to one seller (API.md `SellerOrder`). Exactly one row per
/// `(order_id, seller_id)`; it carries that seller's fulfillment status and tracking number.
final class OrderFulfillment: Model, KeysetPaginatable, @unchecked Sendable {
    static let schema = "order_fulfillments"

    @ID(key: .id) var id: UUID?
    @Parent(key: "order_id") var order: Order
    /// `nil` once the seller deleted their account.
    @OptionalField(key: "seller_id") var sellerID: UUID?
    @Enum(key: "status") var status: OrderStatus
    @Field(key: "subtotal_minor") var subtotalMinor: Int64
    @Field(key: "currency") var currency: String
    @OptionalField(key: "tracking_number") var trackingNumber: String?
    /// `required` after a paid slice is cancelled, `refunded` once the provider returned the money.
    @Enum(key: "refund_status") var refundStatus: RefundStatus
    /// What is (to be) refunded: slice subtotal + its shipping share. `0` while `refundStatus == .none`.
    @Field(key: "refund_minor") var refundMinor: Int64
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}
