import Vapor

/// What a provider needs to start collecting money for an order.
struct PaymentIntent: Sendable {
    let orderID: UUID
    let buyerID: UUID
    let amountMinor: Int64
    let currency: String
}

/// A provider-side payment for an order: its reference (stored on the order) plus the wire
/// `Payment` the client uses to complete it (client secret / redirect URL).
struct ProviderPayment: Sendable {
    let reference: String
    let payment: PaymentDTO
}

enum PaymentConfirmation: Sendable, Equatable {
    case succeeded
    /// Still waiting on the customer or the provider; the webhook will settle it.
    case pending
    case failed(reason: String)
}

/// Result of `PaymentProvider.refund`.
enum RefundOutcome: Sendable, Equatable {
    /// The money is back with the buyer (or irrevocably on its way): the slice becomes `refunded`.
    case refunded
    /// Accepted by the provider but not final yet; stays `required` until confirmed.
    case pending
    /// The provider cannot refund (e.g. `disabled`): stays `required` for manual handling.
    case unsupported
}

/// A verified, provider-neutral webhook event.
struct PaymentWebhookEvent: Sendable {
    enum Outcome: Sendable, Equatable {
        case succeeded
        case failed
        /// Verified but irrelevant to order state (e.g. informational events).
        case ignored
    }

    /// Provider's unique event id — the idempotency key for redeliveries.
    let id: String
    let type: String
    /// Our order id, when the provider echoes it back (metadata / merchant reference). Resolved
    /// first, so an event can be applied even before `orders.payment_reference` is stored.
    let orderID: UUID?
    let paymentReference: String?
    let outcome: Outcome
    /// Raw JSON body, logged in `payment_events.payload`.
    let payload: String
}

/// A pluggable payment gateway (API.md §7.4, PLAN.md D5).
///
/// Adding a real provider (Tap, HyperPay, PayTabs, …) is one new file conforming to this protocol
/// plus one line in `PaymentProviders.make`. Provider-specific credentials are read by that file
/// (e.g. `TAP_SECRET_KEY`); the shared webhook secret is `PAYMENT_WEBHOOK_SECRET`.
protocol PaymentProvider: Sendable {
    /// Value of `PAYMENT_PROVIDER` and the `:provider` webhook path segment.
    var id: String { get }

    /// Creates the provider-side payment. Must be idempotent per `intent.orderID`
    /// (pass it as the provider's idempotency key) because checkout retries may call it again.
    /// Also attach `intent.orderID` as metadata / merchant reference so webhooks can carry it back
    /// (`PaymentWebhookEvent.orderID`): the event may arrive before the returned reference is stored.
    func createPayment(for intent: PaymentIntent) async throws -> ProviderPayment

    /// The wire `Payment` for an existing order (idempotent checkout replays, order polling).
    func payment(reference: String, orderStatus: OrderStatus) async throws -> PaymentDTO

    /// Client-initiated confirmation (`POST /me/orders/:id/confirm-payment`). Real providers
    /// should query their API for the payment's status rather than trust the client.
    func confirm(reference: String, providerReference: String?) async throws -> PaymentConfirmation

    /// Verifies the webhook signature against the **raw** body and parses the event.
    /// Throws `APIError.unauthorized` for a bad signature.
    func parseWebhook(_ request: Request) async throws -> PaymentWebhookEvent

    /// Returns `amountMinor` (in `order.currency`) of a paid order to the buyer — one cancelled
    /// slice at a time. Called after the cancellation committed, at most once per slice.
    func refund(order: Order, amountMinor: Int64) async throws -> RefundOutcome
}

extension PaymentProvider {
    /// `false` for `disabled`: checkout and confirm-payment answer 503, webhooks 404.
    var acceptsPayments: Bool { id != DisabledPaymentProvider.id }
}

/// `PAYMENT_PROVIDER=disabled` — the production default until a real gateway is integrated.
/// The rest of the Store (browse, cart, seller hub, StoreKit entitlements) keeps working;
/// `OrdersController` refuses checkout before any of these methods is reached.
struct DisabledPaymentProvider: PaymentProvider {
    static let id = "disabled"
    var id: String { Self.id }

    func createPayment(for intent: PaymentIntent) async throws -> ProviderPayment { throw PaymentProviders.checkoutUnavailable }
    func payment(reference: String, orderStatus: OrderStatus) async throws -> PaymentDTO { throw PaymentProviders.checkoutUnavailable }
    func confirm(reference: String, providerReference: String?) async throws -> PaymentConfirmation { throw PaymentProviders.checkoutUnavailable }
    func parseWebhook(_ request: Request) async throws -> PaymentWebhookEvent { throw APIError.notFound("Unknown payment provider.") }
    func refund(order: Order, amountMinor: Int64) async throws -> RefundOutcome { .unsupported }
}

enum PaymentProviders {
    /// Every implemented provider id. `stripe`, `tap` and `hyperpay` are reserved by the contract.
    static let implemented = [MockPaymentProvider.id, DisabledPaymentProvider.id]

    /// 503 for checkout / confirm-payment while `PAYMENT_PROVIDER=disabled`.
    static let checkoutUnavailable = APIError(.serviceUnavailable, .unavailable, "Checkout is not available yet. You can keep items in your bag.")

    static func make(_ id: String, config: AppConfig) throws -> any PaymentProvider {
        switch id {
        case DisabledPaymentProvider.id:
            return DisabledPaymentProvider()
        case MockPaymentProvider.id:
            return MockPaymentProvider(webhookSecret: config.paymentWebhookSecret)
        default:
            throw ConfigError.invalid(
                "PAYMENT_PROVIDER",
                "'\(id)' is not implemented (available: \(implemented.joined(separator: ", ")))"
            )
        }
    }
}

extension Application {
    private struct PaymentProviderKey: StorageKey {
        typealias Value = any PaymentProvider
    }

    /// The active provider. Set by `StoreFeature` at boot; tests may replace it.
    var paymentProvider: any PaymentProvider {
        get {
            guard let provider = storage[PaymentProviderKey.self] else {
                fatalError("Payment provider not configured; call configure(_:) first")
            }
            return provider
        }
        set { storage[PaymentProviderKey.self] = newValue }
    }
}
