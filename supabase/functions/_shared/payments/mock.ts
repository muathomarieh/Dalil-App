// Development / test provider (server MockPaymentProvider). No money moves.
//   createPayment  -> requiresAction with clientSecret = the payment reference ("mock_<orderId>")
//   confirm        -> succeeds, unless providerReference == "fail" (simulated decline)
//   webhook        -> POST /payment-webhook/mock, JSON { id, type, reference?, orderId? } with
//                     type payment.succeeded | payment.failed, signed with header
//                     X-Mock-Signature: hex HMAC-SHA256(PAYMENT_WEBHOOK_SECRET, raw body)
//   refund         -> refunded at once (SQL settles mock refunds inline already)
// Never enable it in production.
import { ApiError, timingSafeEqual } from "../http.ts";
import type {
  OrderStatus, Payment, PaymentConfirmation, PaymentIntent, PaymentProvider, PaymentWebhookEvent,
  ProviderPayment, RefundOutcome, RefundRequest,
} from "./provider.ts";

export const MOCK_SIGNATURE_HEADER = "X-Mock-Signature";

export async function hmacSha256Hex(secret: string, body: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body)));
  return Array.from(mac, (b) => b.toString(16).padStart(2, "0")).join("");
}

interface MockWebhookBody {
  id?: unknown;
  type?: unknown;
  reference?: unknown;
  orderId?: unknown;
}

export class MockPaymentProvider implements PaymentProvider {
  readonly id = "mock";
  readonly acceptsPayments = true;

  constructor(private readonly webhookSecret: string) {}

  createPayment(intent: PaymentIntent): Promise<ProviderPayment> {
    const reference = `mock_${intent.orderId}`;
    return Promise.resolve({
      reference,
      payment: { provider: this.id, status: "requiresAction", clientSecret: reference },
    });
  }

  payment(reference: string, orderStatus: OrderStatus): Promise<Payment> {
    const status: Payment["status"] = orderStatus === "pendingPayment"
      ? "requiresAction"
      : orderStatus === "cancelled" ? "failed" : "succeeded";
    return Promise.resolve(
      status === "requiresAction"
        ? { provider: this.id, status, clientSecret: reference }
        : { provider: this.id, status },
    );
  }

  confirm(reference: string, providerReference: string | null): Promise<PaymentConfirmation> {
    if (providerReference === "fail") {
      return Promise.resolve({ kind: "failed", reason: "The mock provider declined this payment." });
    }
    if (providerReference !== null && providerReference !== reference) {
      return Promise.resolve({ kind: "failed", reason: "providerReference does not match this order's payment." });
    }
    return Promise.resolve({ kind: "succeeded" });
  }

  async parseWebhook(req: Request, rawBody: string): Promise<PaymentWebhookEvent> {
    if (rawBody.length === 0) throw ApiError.badRequest("Empty webhook body.");
    const signature = (req.headers.get(MOCK_SIGNATURE_HEADER) ?? "").trim().toLowerCase();
    const expected = await hmacSha256Hex(this.webhookSecret, rawBody);
    if (!signature || !timingSafeEqual(signature, expected)) {
      throw ApiError.unauthorized("Invalid webhook signature.");
    }
    let body: MockWebhookBody;
    try {
      body = JSON.parse(rawBody) as MockWebhookBody;
    } catch {
      throw ApiError.badRequest("Malformed webhook body.");
    }
    if (typeof body.id !== "string" || body.id.length === 0 || typeof body.type !== "string") {
      throw ApiError.badRequest("Malformed webhook body.");
    }
    const outcome: PaymentWebhookEvent["outcome"] = body.type === "payment.succeeded"
      ? "succeeded"
      : body.type === "payment.failed" ? "failed" : "ignored";
    const orderId = typeof body.orderId === "string" &&
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(body.orderId)
      ? body.orderId.toLowerCase()
      : null;
    return {
      id: body.id,
      type: body.type,
      orderId,
      paymentReference: typeof body.reference === "string" ? body.reference : null,
      outcome,
      payload: body,
    };
  }

  refund(_request: RefundRequest): Promise<RefundOutcome> {
    return Promise.resolve("refunded");
  }
}
