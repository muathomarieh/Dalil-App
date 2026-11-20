// Store checkout and payment confirmation (API.md §7.4). Requires the user's JWT.
//
//   POST /checkout                                   { shippingAddress?, idempotencyKey }
//        -> 201 { order: Order, payment: Payment }
//   POST /checkout/orders/:orderId/confirm-payment   { providerReference? }
//        -> 200 Order
//
// Checkout itself is the atomic SQL function public.checkout() (stock reserved, cart cleared). The
// provider payment is created here, after that transaction committed, so no network call runs
// while product rows are locked. If it fails the order stays pendingPayment and retrying with the
// same idempotencyKey creates it (server CheckoutService.withPayment).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, readJson, routeSegments, serve } from "../_shared/http.ts";
import { adminClient, requireUser, rpc } from "../_shared/supabase.ts";
import { activeProvider } from "../_shared/payments/registry.ts";
import { checkoutUnavailable } from "../_shared/payments/disabled.ts";
import type { OrderStatus, Payment, PaymentProvider } from "../_shared/payments/provider.ts";

interface ApiOrder {
  id: string;
  status: OrderStatus;
  totalMinor: number;
  currency: string;
  [key: string]: unknown;
}

interface CheckoutResult {
  order: ApiOrder;
  paymentProvider: string;
  paymentReference?: string;
}

interface CheckoutBody {
  idempotencyKey?: unknown;
  shippingAddress?: unknown;
}

interface ConfirmBody {
  providerReference?: unknown;
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function withPayment(provider: PaymentProvider, buyerId: string, result: CheckoutResult): Promise<Payment> {
  const { order } = result;
  if (result.paymentReference) return provider.payment(result.paymentReference, order.status);
  if (order.status !== "pendingPayment") {
    throw ApiError.conflict(`This order has no payment and is ${order.status}.`);
  }

  let created;
  try {
    created = await provider.createPayment({
      orderId: order.id,
      buyerId,
      amountMinor: order.totalMinor,
      currency: order.currency,
    });
  } catch (error) {
    if (error instanceof ApiError) throw error;
    console.error("createPayment failed", error);
    throw ApiError.paymentFailed("Could not start the payment. Retry with the same idempotencyKey.");
  }

  // First writer wins if two replays race; the loser reports the stored reference.
  const stored = await rpc<{ paymentReference?: string; status: OrderStatus }>(
    adminClient(), "store_record_payment_reference", { p_order_id: order.id, p_reference: created.reference },
  );
  if (stored.paymentReference === created.reference) return created.payment;
  if (!stored.paymentReference) throw ApiError.paymentFailed("Could not start the payment. Retry with the same idempotencyKey.");
  return provider.payment(stored.paymentReference, stored.status);
}

async function checkout(req: Request): Promise<Response> {
  const provider = await activeProvider();
  if (!provider.acceptsPayments) throw checkoutUnavailable();
  const user = await requireUser(req);
  const body = await readJson<CheckoutBody>(req);

  if (typeof body.idempotencyKey !== "string" || body.idempotencyKey.trim().length === 0 || body.idempotencyKey.length > 100) {
    throw ApiError.validation("idempotencyKey must be 1 to 100 characters.");
  }
  if (body.shippingAddress !== undefined && body.shippingAddress !== null && typeof body.shippingAddress !== "object") {
    throw ApiError.badRequest("shippingAddress must be an object.");
  }

  const result = await rpc<CheckoutResult>(user.client, "checkout", {
    p_idempotency_key: body.idempotencyKey,
    p_shipping_address: body.shippingAddress ?? null,
  });
  const payment = await withPayment(provider, user.id, result);
  return json({ order: result.order, payment }, 201);
}

/** Dev `mock` marks the order paid; real providers usually report pending and settle by webhook. */
async function confirmPayment(req: Request, orderId: string): Promise<Response> {
  const provider = await activeProvider();
  if (!provider.acceptsPayments) throw checkoutUnavailable();
  const user = await requireUser(req);
  if (!uuidPattern.test(orderId)) throw ApiError.notFound("Order not found.");
  const body = await readJson<ConfirmBody>(req);
  const providerReference = typeof body.providerReference === "string" ? body.providerReference : null;

  // RLS: only the buyer can read the row.
  const { data: order, error } = await user.client
    .from("orders")
    .select("id, status, payment_provider, payment_reference")
    .eq("id", orderId)
    .maybeSingle();
  if (error) throw ApiError.notFound("Order not found.");
  if (!order) throw ApiError.notFound("Order not found.");

  const status = order.status as OrderStatus;
  if (status === "paid" || status === "shipped" || status === "delivered") {
    return json(await rpc(user.client, "my_order", { p_order_id: orderId }));
  }
  if (status === "cancelled" || status === "refunded") {
    throw ApiError.conflict(`This order was ${status}; it can no longer be paid.`);
  }
  if (order.payment_provider !== provider.id || !order.payment_reference) {
    throw ApiError.paymentFailed("This order has no active payment. Retry checkout with the same idempotencyKey.");
  }

  const confirmation = await provider.confirm(order.payment_reference as string, providerReference);
  switch (confirmation.kind) {
    case "succeeded":
      await rpc(adminClient(), "store_mark_order_paid", { p_order_id: orderId });
      break;
    case "pending":
      break;
    case "failed":
      // API.md §7.4: a declined payment cancels the order and restores its stock.
      await rpc(adminClient(), "store_cancel_unpaid_order", { p_order_id: orderId });
      throw ApiError.paymentFailed(confirmation.reason);
  }
  return json(await rpc(user.client, "my_order", { p_order_id: orderId }));
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const segments = routeSegments(req, "checkout");
  if (segments.length === 0) return checkout(req);
  if (segments.length === 3 && segments[0] === "orders" && segments[2] === "confirm-payment") {
    return confirmPayment(req, segments[1]);
  }
  throw ApiError.notFound("Not found.");
});
