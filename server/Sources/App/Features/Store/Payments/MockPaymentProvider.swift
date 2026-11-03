import Crypto
import Vapor

/// Development / test provider. No money moves.
///
/// - `createPayment` returns `requiresAction` with `clientSecret` = the payment reference.
/// - `confirm` succeeds, unless `providerReference == "fail"` (lets the app exercise the failure path).
/// - Webhook: `POST /v1/webhooks/payments/mock` with JSON `{ "id", "type", "reference"?, "orderId"? }`
///   where `type` is `payment.succeeded` or `payment.failed` and `orderId` plays the role of a real
///   provider's metadata, signed with header
///   `X-Mock-Signature: <hex HMAC-SHA256(PAYMENT_WEBHOOK_SECRET, raw body)>`.
/// - `refund` succeeds immediately.
///
/// Refused at boot in production (see `AppConfig`).
struct MockPaymentProvider: PaymentProvider {
    static let id = "mock"
    static let signatureHeader = "X-Mock-Signature"

    let webhookSecret: String
    var id: String { Self.id }

    func createPayment(for intent: PaymentIntent) async throws -> ProviderPayment {
        let reference = "mock_" + intent.orderID.wire
        return ProviderPayment(
            reference: reference,
            payment: PaymentDTO(provider: id, status: .requiresAction, clientSecret: reference, redirectURL: nil)
        )
    }

    func payment(reference: String, orderStatus: OrderStatus) async throws -> PaymentDTO {
        let status: PaymentDTO.Status = switch orderStatus {
        case .pendingPayment: .requiresAction
        case .cancelled: .failed
        case .paid, .shipped, .delivered, .refunded: .succeeded
        }
        return PaymentDTO(provider: id, status: status, clientSecret: status == .requiresAction ? reference : nil, redirectURL: nil)
    }

    func confirm(reference: String, providerReference: String?) async throws -> PaymentConfirmation {
        if providerReference == "fail" { return .failed(reason: "The mock provider declined this payment.") }
        if let providerReference, providerReference != reference {
            return .failed(reason: "providerReference does not match this order's payment.")
        }
        return .succeeded
    }

    private struct WebhookBody: Decodable {
        let id: String
        let type: String
        let reference: String?
        let orderId: String?
    }

    func parseWebhook(_ request: Request) async throws -> PaymentWebhookEvent {
        guard let body = request.body.data, body.readableBytes > 0 else {
            throw APIError.badRequest("Empty webhook body.")
        }
        let bytes = Data(body.readableBytesView)
        guard let signature = request.headers.first(name: Self.signatureHeader),
              Self.isValid(signature: signature, body: bytes, secret: webhookSecret)
        else {
            throw APIError.unauthorized("Invalid webhook signature.")
        }
        let event: WebhookBody
        do {
            event = try JSONDecoder().decode(WebhookBody.self, from: bytes)
        } catch {
            throw APIError.badRequest("Malformed webhook body.")
        }
        let outcome: PaymentWebhookEvent.Outcome = switch event.type {
        case "payment.succeeded": .succeeded
        case "payment.failed": .failed
        default: .ignored
        }
        return PaymentWebhookEvent(
            id: event.id,
            type: event.type,
            orderID: event.orderId.flatMap(UUID.init(uuidString:)),
            paymentReference: event.reference,
            outcome: outcome,
            payload: String(decoding: bytes, as: UTF8.self)
        )
    }

    func refund(order: Order, amountMinor: Int64) async throws -> RefundOutcome {
        .refunded
    }

    static func sign(_ body: Data, secret: String) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: body, using: SymmetricKey(data: Data(secret.utf8)))
        return mac.hexEncoded
    }

    /// Constant-time comparison of the hex signature.
    static func isValid(signature: String, body: Data, secret: String) -> Bool {
        let expected = Array(sign(body, secret: secret).utf8)
        let given = Array(signature.trimmingCharacters(in: .whitespaces).lowercased().utf8)
        guard expected.count == given.count else { return false }
        return zip(expected, given).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
