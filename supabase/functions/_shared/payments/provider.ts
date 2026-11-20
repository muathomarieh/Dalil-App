// A pluggable payment gateway (API.md §7.4, PLAN.md D5), ported from the server's
// PaymentProvider protocol. Adding a real provider (Tap, HyperPay, PayTabs, ...) is one new file
// implementing this interface, one line in registry.ts and a migration widening
// private.store_settings.payment_provider. Provider credentials are read from Deno.env by that file.

export type OrderStatus = "pendingPayment" | "paid" | "shipped" | "delivered" | "cancelled" | "refunded";

/** What a provider needs to start collecting money for an order. */
export interface PaymentIntent {
  orderId: string;
  buyerId: string;
  amountMinor: number;
  currency: string;
}

/** API.md `Payment`. Optional fields are omitted when absent. */
export interface Payment {
  provider: string;
  status: "requiresAction" | "succeeded" | "failed";
  clientSecret?: string;
  redirectURL?: string;
}

/** A provider-side payment: its reference (stored on the order) plus the wire Payment. */
export interface ProviderPayment {
  reference: string;
  payment: Payment;
}

export type PaymentConfirmation =
  | { kind: "succeeded" }
  | { kind: "pending" } // still waiting; the webhook settles it
  | { kind: "failed"; reason: string };

/** refunded: money is back (slice becomes refunded) · pending: accepted, not final · unsupported: manual. */
export type RefundOutcome = "refunded" | "pending" | "unsupported";

export interface RefundRequest {
  sliceId: string;
  orderId: string;
  paymentReference: string | null;
  amountMinor: number;
  currency: string;
}

/** A verified, provider-neutral webhook event. */
export interface PaymentWebhookEvent {
  /** Provider's unique event id: the idempotency key for redeliveries. */
  id: string;
  type: string;
  /** Our order id when the provider echoes it back (metadata / merchant reference). */
  orderId: string | null;
  paymentReference: string | null;
  outcome: "succeeded" | "failed" | "ignored";
  /** Raw JSON body, logged in private.payment_events.payload. */
  payload: unknown;
}

export interface PaymentProvider {
  /** Value of private.store_settings.payment_provider and the webhook path segment. */
  readonly id: string;
  /** false for `disabled`: checkout and confirm-payment answer 503, webhooks 404. */
  readonly acceptsPayments: boolean;

  /** Must be idempotent per intent.orderId (pass it as the provider's idempotency key) and attach
   *  orderId as metadata so webhooks can carry it back before the reference is stored. */
  createPayment(intent: PaymentIntent): Promise<ProviderPayment>;

  /** The wire Payment for an existing order (checkout replays, polling). */
  payment(reference: string, orderStatus: OrderStatus): Promise<Payment>;

  /** Client-initiated confirmation. Real providers query their API instead of trusting the client. */
  confirm(reference: string, providerReference: string | null): Promise<PaymentConfirmation>;

  /** Verifies the signature against the RAW body (ApiError 401 otherwise) and parses the event. */
  parseWebhook(req: Request, rawBody: string): Promise<PaymentWebhookEvent>;

  /** Returns amountMinor of a paid order to the buyer, one cancelled slice at a time. */
  refund(request: RefundRequest): Promise<RefundOutcome>;
}
