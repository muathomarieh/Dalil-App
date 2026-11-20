// Provider registry (server PaymentProviders.make). The active id comes from the database
// (private.store_settings.payment_provider via store_config()), so SQL and functions agree.
import { ApiError, requireEnv } from "../http.ts";
import { storeConfig } from "../supabase.ts";
import { DisabledPaymentProvider } from "./disabled.ts";
import { MockPaymentProvider } from "./mock.ts";
import type { PaymentProvider } from "./provider.ts";

export const implementedProviders = ["mock", "disabled"] as const;

export function providerFor(id: string): PaymentProvider {
  switch (id) {
    case "disabled":
      return new DisabledPaymentProvider();
    case "mock": {
      if (Deno.env.get("DALIL_ENV") === "production") {
        throw new ApiError("internal", "The mock payment provider is refused in production.");
      }
      const secret = requireEnv("PAYMENT_WEBHOOK_SECRET");
      if (new TextEncoder().encode(secret).length < 32) {
        throw new ApiError("internal", "PAYMENT_WEBHOOK_SECRET must be at least 32 bytes.");
      }
      return new MockPaymentProvider(secret);
    }
    // case "tap": return new TapPaymentProvider(requireEnv("TAP_SECRET_KEY"), ...);
    default:
      throw new ApiError("internal", `Payment provider '${id}' is not implemented.`);
  }
}

/** The provider configured in the database right now. */
export async function activeProvider(): Promise<PaymentProvider> {
  return providerFor((await storeConfig()).paymentProvider);
}
