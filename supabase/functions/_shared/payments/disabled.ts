// `disabled`: the production default until a real gateway is integrated (server
// DisabledPaymentProvider). Browse, cart, seller hub and StoreKit entitlements keep working;
// checkout / confirm-payment answer 503 `unavailable`, webhooks 404, refunds stay `required`.
import { ApiError } from "../http.ts";
import type {
  Payment, PaymentConfirmation, PaymentProvider, PaymentWebhookEvent, ProviderPayment, RefundOutcome,
} from "./provider.ts";

export const checkoutUnavailable = () =>
  ApiError.unavailable("Checkout is not available yet. You can keep items in your bag.");

export class DisabledPaymentProvider implements PaymentProvider {
  readonly id = "disabled";
  readonly acceptsPayments = false;

  createPayment(): Promise<ProviderPayment> { return Promise.reject(checkoutUnavailable()); }
  payment(): Promise<Payment> { return Promise.reject(checkoutUnavailable()); }
  confirm(): Promise<PaymentConfirmation> { return Promise.reject(checkoutUnavailable()); }
  parseWebhook(): Promise<PaymentWebhookEvent> { return Promise.reject(ApiError.notFound("Unknown payment provider.")); }
  refund(): Promise<RefundOutcome> { return Promise.resolve("unsupported"); }
}
