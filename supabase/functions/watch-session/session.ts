// The one-time token behind "the watch signs in through the iPhone" (docs/AI_PLAN.md §12).
// `auth.admin.generateLink({ type: "magiclink" })` makes a magic link without sending any email;
// its hashed token, verified on the watch (`verifyOTP(tokenHash, type: magiclink)`), becomes the
// watch's own session with its own refresh token.
import { ApiError } from "../_shared/http.ts";

/** `generateLink`'s answer -> the hashed token, or 503 when it is missing. */
export function hashedToken(data: { properties?: { hashed_token?: unknown } | null } | null): string {
  const token = data?.properties?.hashed_token;
  if (typeof token !== "string" || token.length === 0) {
    throw ApiError.unavailable("Couldn't connect your watch right now. Please try again.");
  }
  return token;
}

/** Only accounts with an email can use magic links (every Dalil sign-in method has one). */
export function requireEmail(user: { email?: string | null } | null | undefined): string {
  const email = user?.email?.trim();
  if (!email) throw ApiError.validation("This account has no email address, so it can't connect a watch.");
  return email;
}
