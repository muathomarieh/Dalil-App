// App Store Server Notifications v2: POST /app-store-notifications { signedPayload }
// Deploy with verify_jwt = false (Apple sends no Supabase JWT); trust comes from the JWS chain.
// Set this URL as the Production and Sandbox Server Notification URL (Version 2) in App Store Connect.
//
// REFUND / REVOKE revoke the entitlement, REFUND_REVERSED restores it, renewals / expiry update it
// (public.store_apply_app_store_notification, idempotent per notificationUUID).
// -> 200 { received: true, duplicate, outcome }; 400 on a payload that fails verification (Apple
//    retries non-2xx answers, which cannot help a forged or foreign payload).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, readJson, serve } from "../_shared/http.ts";
import { adminClient, rpc } from "../_shared/supabase.ts";
import { AppleVerificationError, appleConfigFromEnv, verifyNotification } from "../_shared/apple.ts";

interface Body {
  signedPayload?: unknown;
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const body = await readJson<Body>(req);
  if (typeof body.signedPayload !== "string" || body.signedPayload.length === 0 || body.signedPayload.length > 65536) {
    throw ApiError.badRequest("signedPayload is required.");
  }

  let notification;
  try {
    notification = await verifyNotification(body.signedPayload, appleConfigFromEnv());
  } catch (error) {
    if (error instanceof AppleVerificationError) {
      console.warn(`Rejected App Store notification: ${error.why}`);
      throw ApiError.badRequest(`signedPayload failed verification (${error.why}).`);
    }
    throw error;
  }

  const result = await rpc<{ duplicate: boolean; outcome: string }>(adminClient(), "store_apply_app_store_notification", {
    p_notification_uuid: notification.notificationUUID,
    p_type: notification.notificationType,
    p_subtype: notification.subtype,
    p_transaction: notification.transaction,
    p_payload: notification.payload,
  });
  return json({ received: true, ...result });
});
