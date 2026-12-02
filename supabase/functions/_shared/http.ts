// HTTP helpers shared by the Store Edge Functions: the API.md §0 error shape
// `{ error: true, code, reason }` and the mapping from PostgREST / Postgres errors.
//
// Store SQL raises SQLSTATE `PT<status>` with `hint` = API error code (private.raise_api), so a
// PostgREST error { code: "PT422", message, hint: "validation_failed" } becomes
// HTTP 422 { error: true, code: "validation_failed", reason: message }.

export type ApiErrorCode =
  | "bad_request"
  | "unauthorized"
  | "forbidden"
  | "not_found"
  | "conflict"
  | "validation_failed"
  | "payment_failed"
  | "rate_limited"
  | "unavailable"
  | "internal";

const statusByCode: Record<ApiErrorCode, number> = {
  bad_request: 400,
  unauthorized: 401,
  payment_failed: 402,
  forbidden: 403,
  not_found: 404,
  conflict: 409,
  validation_failed: 422,
  rate_limited: 429,
  internal: 500,
  unavailable: 503,
};

export class ApiError extends Error {
  readonly status: number;
  readonly code: ApiErrorCode;

  constructor(code: ApiErrorCode, reason: string, status?: number) {
    super(reason);
    this.code = code;
    this.status = status ?? statusByCode[code];
  }

  static badRequest(reason: string) { return new ApiError("bad_request", reason); }
  static unauthorized(reason: string) { return new ApiError("unauthorized", reason); }
  static forbidden(reason: string) { return new ApiError("forbidden", reason); }
  static notFound(reason: string) { return new ApiError("not_found", reason); }
  static conflict(reason: string) { return new ApiError("conflict", reason); }
  static validation(reason: string) { return new ApiError("validation_failed", reason); }
  static paymentFailed(reason: string) { return new ApiError("payment_failed", reason); }
  static rateLimited(reason: string) { return new ApiError("rate_limited", reason); }
  static unavailable(reason: string) { return new ApiError("unavailable", reason); }
}

/** Shape of `error` returned by supabase-js for PostgREST calls. */
export interface PostgrestErrorLike {
  code?: string;
  message?: string;
  hint?: string | null;
  details?: string | null;
}

const knownCodes = new Set<string>(Object.keys(statusByCode));

export function fromPostgrest(error: PostgrestErrorLike): ApiError {
  const sqlstate = error.code ?? "";
  const message = error.message ?? "Request failed.";
  if (/^PT\d{3}$/.test(sqlstate)) {
    const status = Number(sqlstate.slice(2));
    const hint = error.hint ?? "";
    const code = (knownCodes.has(hint) ? hint : "internal") as ApiErrorCode;
    return new ApiError(code, code === "internal" ? "Something went wrong." : message, status);
  }
  switch (sqlstate) {
    case "42501": // insufficient_privilege / RLS violation
      return ApiError.forbidden("You are not allowed to do that.");
    case "23514": // check_violation
    case "22P02": // invalid_text_representation (e.g. bad uuid)
      return ApiError.validation(message);
    case "23505": // unique_violation
      return ApiError.conflict(message);
    case "23503": // foreign_key_violation
      return ApiError.validation(message);
    default:
      console.error("Unexpected database error", error);
      return new ApiError("internal", "Something went wrong.");
  }
}

export function json(body: unknown, status = 200, headers: HeadersInit = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", ...headers },
  });
}

export function errorResponse(error: unknown): Response {
  const apiError = error instanceof ApiError ? error : null;
  if (!apiError) console.error("Unhandled error", error);
  const status = apiError?.status ?? 500;
  return json({
    error: true,
    code: apiError?.code ?? "internal",
    reason: apiError?.message ?? "Something went wrong.",
  }, status);
}

/** Wraps a handler so every thrown error becomes the API error shape. */
export function serve(handler: (req: Request) => Promise<Response>): void {
  Deno.serve(async (req: Request) => {
    try {
      return await handler(req);
    } catch (error) {
      return errorResponse(error);
    }
  });
}

/** Path segments after the function name: `/checkout/orders/x/confirm-payment` -> ["orders","x","confirm-payment"]. */
export function routeSegments(req: Request, functionName: string): string[] {
  const parts = new URL(req.url).pathname.split("/").filter((p) => p.length > 0);
  const index = parts.indexOf(functionName);
  return index >= 0 ? parts.slice(index + 1) : parts;
}

export async function readJson<T>(req: Request): Promise<T> {
  const text = await req.text();
  if (text.trim() === "") return {} as T;
  try {
    return JSON.parse(text) as T;
  } catch {
    throw ApiError.badRequest("Malformed JSON body.");
  }
}

export function requireEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new ApiError("internal", `Server misconfigured (${name} missing).`);
  return value;
}

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A canonical (hyphenated) UUID, any case. */
export function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID_PATTERN.test(value);
}

/** Constant-time string comparison. */
export function timingSafeEqual(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  if (x.length !== y.length) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}
