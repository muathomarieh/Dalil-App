// Watch sign-in (docs/AI_PLAN.md §12): POST /watch-session   -> 200 { tokenHash, userId }
// Requires the user's JWT. The iPhone app calls this and passes the token to its paired Apple Watch
// over WatchConnectivity; the watch verifies it once to get its own session. The token is single-use
// and expires with the project's OTP expiry. No email is sent.
//
// Failures: 401 no session, 422 account without email, 503 Auth trouble.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { ApiError, json, serve } from "../_shared/http.ts";
import { adminClient, requireUser } from "../_shared/supabase.ts";
import { hashedToken, requireEmail } from "./session.ts";

serve(async (req) => {
  if (req.method !== "POST") throw ApiError.notFound("Not found.");
  const { id: userId } = await requireUser(req);
  const admin = adminClient();

  const { data: found, error: lookupError } = await admin.auth.admin.getUserById(userId);
  if (lookupError) {
    console.error("User lookup failed", lookupError);
    throw ApiError.unavailable("Couldn't connect your watch right now. Please try again.");
  }
  const email = requireEmail(found.user);

  const { data, error } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  if (error) {
    console.error("generateLink failed", error);
    throw ApiError.unavailable("Couldn't connect your watch right now. Please try again.");
  }
  return json({ tokenHash: hashedToken(data), userId });
});
