// Supabase clients for the Store Edge Functions.
//   adminClient()  service role: calls the service-only store_* RPCs. Never leaves the server.
//   userClient()   the caller's JWT: RLS and auth.uid() apply (checkout, reading own orders).
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { ApiError, fromPostgrest, type PostgrestErrorLike, requireEnv } from "./http.ts";

const clientOptions = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };

let admin: SupabaseClient | null = null;

export function adminClient(): SupabaseClient {
  admin ??= createClient(requireEnv("SUPABASE_URL"), requireEnv("SUPABASE_SERVICE_ROLE_KEY"), clientOptions);
  return admin;
}

function bearerToken(req: Request): string {
  const header = req.headers.get("Authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) throw ApiError.unauthorized("Sign in first.");
  return match[1].trim();
}

export function userClient(req: Request): SupabaseClient {
  const key = Deno.env.get("SUPABASE_ANON_KEY") ?? requireEnv("SUPABASE_PUBLISHABLE_KEY");
  return createClient(requireEnv("SUPABASE_URL"), key, {
    ...clientOptions,
    global: { headers: { Authorization: `Bearer ${bearerToken(req)}` } },
  });
}

/** The signed-in caller (verified with Supabase Auth) plus a client acting as them. */
export async function requireUser(req: Request): Promise<{ id: string; client: SupabaseClient }> {
  const token = bearerToken(req);
  const { data, error } = await adminClient().auth.getUser(token);
  if (error || !data.user) throw ApiError.unauthorized("Your session has expired. Sign in again.");
  return { id: data.user.id, client: userClient(req) };
}

/** Calls an RPC and maps database errors to ApiError. */
export async function rpc<T>(client: SupabaseClient, fn: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await client.rpc(fn, args);
  if (error) throw fromPostgrest(error as PostgrestErrorLike);
  return data as T;
}

export interface StoreConfig {
  checkoutEnabled: boolean;
  paymentProvider: string;
  currencies: string[];
}

/** private.store_settings via public.store_config(): the single source of the active provider. */
export function storeConfig(): Promise<StoreConfig> {
  return rpc<StoreConfig>(adminClient(), "store_config");
}
