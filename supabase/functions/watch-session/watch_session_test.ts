// Offline unit tests for the watch-session helpers:
//   deno test supabase/functions/watch-session/
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { ApiError } from "../_shared/http.ts";
import { hashedToken, requireEmail } from "./session.ts";

Deno.test("hashedToken takes generateLink's hashed token", () => {
  assertEquals(hashedToken({ properties: { hashed_token: "abc123" } }), "abc123");
});

Deno.test("hashedToken fails as unavailable when Auth returned none", () => {
  for (const data of [null, {}, { properties: null }, { properties: { hashed_token: "" } }]) {
    const error = assertThrows(() => hashedToken(data), ApiError);
    assertEquals(error.status, 503);
  }
});

Deno.test("requireEmail needs an address", () => {
  assertEquals(requireEmail({ email: " muath@example.com " }), "muath@example.com");
  for (const user of [null, undefined, {}, { email: "" }, { email: null }]) {
    const error = assertThrows(() => requireEmail(user), ApiError);
    assertEquals(error.status, 422);
  }
});
