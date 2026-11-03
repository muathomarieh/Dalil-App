import Fluent
import Vapor

/// Settles refunds recorded by cancelling paid slices (`refund_status = required`).
///
/// Runs **after** the cancellation committed, so no provider call happens while order rows are
/// locked. A slice becomes `refunded` only when the provider reports `.refunded`; `.pending`,
/// `.unsupported` (`PAYMENT_PROVIDER=disabled`), a different active provider or an error leave it
/// `required` — visible to the buyer as `Order.refundPendingMinor` and to the seller as
/// `SellerOrder.refundStatus` — for a later retry or manual handling.
enum OrderRefunds {
    static func settle(_ sliceIDs: [UUID], provider: any PaymentProvider, on db: any Database, logger: Logger) async {
        for sliceID in sliceIDs {
            do {
                guard let slice = try await OrderFulfillment.find(sliceID, on: db), slice.refundStatus == .required,
                      let order = try await Order.find(slice.$order.id, on: db)
                else { continue }
                guard provider.acceptsPayments, order.paymentProvider == provider.id else {
                    logger.warning("Refund of \(slice.refundMinor) \(order.currency) for slice \(sliceID) stays required: order was paid via '\(order.paymentProvider)', active provider is '\(provider.id)'.")
                    continue
                }
                switch try await provider.refund(order: order, amountMinor: slice.refundMinor) {
                case .refunded:
                    try await OrderTransitions.markRefunded(sliceID: sliceID, on: db)
                case .pending, .unsupported:
                    logger.notice("Refund of \(slice.refundMinor) \(order.currency) for slice \(sliceID) is not settled yet.")
                }
            } catch {
                logger.warning("Refund for slice \(sliceID) failed; it stays required: \(String(reflecting: error))")
            }
        }
    }
}
