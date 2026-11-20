// Settles refunds recorded by cancelling paid slices (server OrderRefunds), for real providers.
// `mock` refunds are already settled inline by SQL; `disabled` (or an order paid through another
// provider) stays `required` for manual handling.
//
//   POST /settle-refunds   (no body)  -> 200 { checked, refunded, pending, skipped, failed }
//
// Server-only: call it with `Authorization: Bearer <service role key>` or the header
// `X-Cron-Secret: <CRON_SECRET>` (e.g. from pg_cron + pg_net every few minutes).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, serve, timingSafeEqual } from "../_shared/http.ts";
import { adminClient, rpc } from "../_shared/supabase.ts";
import { activeProvider } from "../_shared/payments/registry.ts";

interface PendingRefund {
  slice_id: string;
  order_id: string;
  amount_minor: number;
  currency: string;
  payment_provider: string;
  payment_reference: string | null;
}

function authorized(req: Request): boolean {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const cronSecret = Deno.env.get("CRON_SECRET") ?? "";
  const bearer = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  const cron = (req.headers.get("X-Cron-Secret") ?? "").trim();
  return (serviceKey.length > 0 && timingSafeEqual(bearer, serviceKey)) ||
    (cronSecret.length >= 32 && timingSafeEqual(cron, cronSecret));
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  if (!authorized(req)) throw ApiError.unauthorized("Server-only endpoint.");

  const provider = await activeProvider();
  const pending = await rpc<PendingRefund[]>(adminClient(), "store_pending_refunds", { p_limit: 50 });
  const summary = { checked: pending.length, refunded: 0, pending: 0, skipped: 0, failed: 0 };

  for (const refund of pending) {
    if (!provider.acceptsPayments || refund.payment_provider !== provider.id) {
      summary.skipped++;
      continue;
    }
    try {
      const outcome = await provider.refund({
        sliceId: refund.slice_id,
        orderId: refund.order_id,
        paymentReference: refund.payment_reference,
        amountMinor: refund.amount_minor,
        currency: refund.currency,
      });
      if (outcome === "refunded") {
        await rpc(adminClient(), "store_mark_slice_refunded", { p_slice_id: refund.slice_id });
        summary.refunded++;
      } else {
        summary.pending++;
      }
    } catch (error) {
      console.warn(`Refund for slice ${refund.slice_id} failed; it stays required`, error);
      summary.failed++;
    }
  }
  return json(summary);
});
