// Payment provider webhooks (API.md §7.4): POST /payment-webhook/:provider
// Deploy with verify_jwt = false: providers do not send a Supabase JWT; the provider verifies its
// own signature on the raw body instead (401 otherwise).
//
// -> 200 { received: true, duplicate: Bool }   redeliveries are no-ops (unique provider, event_id)
// -> 404 unknown or disabled provider
// -> 409 the event's order cannot be resolved yet (nothing recorded, the provider retries)
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, routeSegments, serve } from "../_shared/http.ts";
import { adminClient, rpc } from "../_shared/supabase.ts";
import { activeProvider } from "../_shared/payments/registry.ts";

const MAX_BODY_BYTES = 256 * 1024;

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const [providerId, ...rest] = routeSegments(req, "payment-webhook");
  const provider = await activeProvider();
  if (!providerId || rest.length > 0 || !provider.acceptsPayments || providerId !== provider.id) {
    throw ApiError.notFound("Unknown payment provider.");
  }

  const rawBody = await req.text();
  if (new TextEncoder().encode(rawBody).length > MAX_BODY_BYTES) throw ApiError.badRequest("Webhook body too large.");
  const event = await provider.parseWebhook(req, rawBody);

  const result = await rpc<{ received: boolean; duplicate: boolean }>(adminClient(), "store_apply_payment_event", {
    p_provider: provider.id,
    p_event_id: event.id,
    p_type: event.type,
    p_outcome: event.outcome,
    p_order_id: event.orderId,
    p_payment_reference: event.paymentReference,
    p_payload: event.payload,
  });
  return json(result);
});
