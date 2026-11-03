import Fluent
import Vapor

/// A verified StoreKit 2 purchase of a Dalil digital product. One row per `originalTransactionId`
/// (subscription renewals update the same row).
final class Entitlement: Model, @unchecked Sendable {
    static let schema = "entitlements"

    @ID(key: .id) var id: UUID?
    @Field(key: "user_id") var userID: UUID
    @Field(key: "product_id") var productID: UUID
    @Field(key: "app_store_product_id") var appStoreProductID: String
    @Field(key: "original_transaction_id") var originalTransactionID: String
    @Field(key: "transaction_id") var transactionID: String
    /// Original purchase date (first purchase of a subscription).
    @Field(key: "purchased_at") var purchasedAt: Date
    /// Purchase date of the newest transaction seen; older transactions never overwrite newer state.
    @Field(key: "latest_purchase_at") var latestPurchaseAt: Date
    @OptionalField(key: "expires_at") var expiresAt: Date?
    @OptionalField(key: "revoked_at") var revokedAt: Date?
    /// App Store environment the transaction came from (`Production`, `Sandbox`, `Xcode`).
    @Field(key: "environment") var environment: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}
}
