import Fluent
import Vapor

/// API.md §7: sellers, products, cart, checkout, payments and StoreKit 2 entitlements.
struct StoreFeature: FeatureModule {
    var migrations: [any Migration] {
        [CreateSellerProfiles(), CreateProducts(), CreateCartItems(), CreateOrders(), CreatePaymentEvents(), CreateEntitlements()]
    }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        let config = app.config
        app.paymentProvider = try PaymentProviders.make(config.paymentProvider, config: config)
        app.appleTransactionVerifier = try AppStoreTransactionVerifier(
            rootCertificates: try AppleRootCertificates.load(),
            bundleID: config.appleBundleID,
            appAppleID: config.appleAppAppleID,
            allowXcode: config.appleAllowXcodeTransactions,
            onlineChecks: config.appleOnlineChecks
        )

        try routes.register(collection: StoreBrowseController())
        try routes.register(collection: SellerController())
        try routes.register(collection: CartController())
        try routes.register(collection: OrdersController())
        try routes.register(collection: EntitlementsController())
        try routes.register(collection: PaymentWebhooksController())
    }
}
