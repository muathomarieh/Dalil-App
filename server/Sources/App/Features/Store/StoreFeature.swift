import Fluent
import Vapor

/// API.md §7: sellers, products, cart, checkout, payments and StoreKit 2 entitlements.
struct StoreFeature: FeatureModule {
    var migrations: [any Migration] {
        [CreateSellerProfiles(), CreateProducts(), CreateCartItems(), CreateOrders(), CreatePaymentEvents(), CreateEntitlements(),
         OrdersSurviveAccountDeletion(), AddFulfillmentRefunds()]
    }

    func boot(app: Application, routes: any RoutesBuilder) throws {
        let config = app.config
        // Only `serve` needs a working provider; `migrate` / `seed` must never fail on payment config.
        do {
            app.paymentProvider = try PaymentProviders.make(config.paymentProvider, config: config)
        } catch where !app.isServeCommand {
            app.logger.warning("Payment provider unavailable for this command (\(error)); checkout disabled.")
            app.paymentProvider = DisabledPaymentProvider()
        }
        app.appleTransactionVerifier = try AppStoreTransactionVerifier(
            rootCertificates: try AppleRootCertificates.load(),
            bundleID: config.appleBundleID,
            appAppleID: config.appleAppAppleID,
            allowXcode: config.appleAllowXcodeTransactions,
            onlineChecks: config.appleOnlineChecks
        )

        app.lifecycle.use(PendingOrderExpiry(timeout: config.orderPaymentTimeout, interval: config.orderExpiryInterval))

        try routes.register(collection: StoreBrowseController())
        try routes.register(collection: SellerController())
        try routes.register(collection: CartController())
        try routes.register(collection: OrdersController())
        try routes.register(collection: EntitlementsController())
        try routes.register(collection: PaymentWebhooksController())
    }
}
