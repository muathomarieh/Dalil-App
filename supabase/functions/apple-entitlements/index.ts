// StoreKit 2 digital purchases (API.md §7.5): POST /apple-entitlements { signedTransaction }
// Requires the user's JWT. Verifies the JWS (x5c chain to Apple Root CA - G3, ES256, bundle id,
// environment), then grants with the service role (public.store_grant_apple_entitlement).
//
// -> 200 [Entitlement]  all of the caller's active entitlements (idempotent per originalTransactionId)
// -> 422 failed verification or unknown / inactive product · 403 appAccountToken is another user
// -> 409 already linked to another account
// GET /me/entitlements is a plain select on public.active_entitlements (no function needed).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, readJson, serve } from "../_shared/http.ts";
import { adminClient, requireUser, rpc } from "../_shared/supabase.ts";
import { AppleVerificationError, appleConfigFromEnv, verifyTransaction } from "../_shared/apple.ts";

interface Body {
  signedTransaction?: unknown;
}

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const user = await requireUser(req);
  const body = await readJson<Body>(req);
  if (typeof body.signedTransaction !== "string" || body.signedTransaction.length === 0 || body.signedTransaction.length > 32768) {
    throw ApiError.validation("signedTransaction must be a StoreKit 2 JWS (1 to 32768 characters).");
  }

  let transaction;
  try {
    transaction = await verifyTransaction(body.signedTransaction, appleConfigFromEnv());
  } catch (error) {
    if (error instanceof AppleVerificationError) {
      console.info(`Rejected StoreKit transaction: ${error.why}`);
      throw ApiError.validation(`signedTransaction failed verification (${error.why}).`);
    }
    throw error;
  }

  const entitlements = await rpc<unknown[]>(adminClient(), "store_grant_apple_entitlement", {
    p_user_id: user.id,
    p_transaction: transaction,
  });
  return json(entitlements);
});
