// StoreKit 2 / App Store Server Notifications v2 JWS verification, ported from the server's
// AppStoreTransactionVerifier (Apple's SignedDataVerifier):
//   - header alg ES256 with a 3-certificate x5c chain (leaf, intermediate, root)
//   - the root must be byte-identical to the pinned Apple Root CA - G3 (SHA-256 checked at load)
//   - intermediate signed by the root, leaf signed by the intermediate, both valid at the
//     transaction's signedDate, intermediate is a CA
//   - Apple OIDs: leaf 1.2.840.113635.100.6.11.1, intermediate 1.2.840.113635.100.6.2.1
//   - the JWS signature with the leaf key, then bundleId and environment
// Accepted environments: Sandbox always (TestFlight / App Review), Production only when
// APPLE_APP_APPLE_ID is set, Xcode (unsigned local StoreKit testing) only when
// APPLE_ALLOW_XCODE_TRANSACTIONS=true (never in production).
// Not ported: OCSP revocation checks of the certificate chain (see NOTES_STORE.md).
import * as x509 from "npm:@peculiar/x509@1.12.3";
import { compactVerify, decodeJwt, decodeProtectedHeader, importX509 } from "npm:jose@5.9.6";
import { requireEnv } from "./http.ts";

x509.cryptoProvider.set(crypto);

// https://www.apple.com/certificateauthority/AppleRootCA-G3.cer (same file as server/Sources/App/Resources).
const APPLE_ROOT_CA_G3_PEM = `-----BEGIN CERTIFICATE-----
MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwS
QXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9u
IEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcN
MTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBS
b290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9y
aXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49
AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtf
TjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517
IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySr
MA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gA
MGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4
at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM
6BgD56KyKA==
-----END CERTIFICATE-----`;
const APPLE_ROOT_CA_G3_SHA256 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";
const OID_APPLE_LEAF = "1.2.840.113635.100.6.11.1";
const OID_APPLE_INTERMEDIATE = "1.2.840.113635.100.6.2.1";

/** Verification failed; never retry with the same JWS. `why` mirrors Apple's error names. */
export class AppleVerificationError extends Error {
  constructor(readonly why: string) {
    super(why);
  }
}

export interface AppleConfig {
  bundleId: string;
  appAppleId: number | null;
  allowXcode: boolean;
}

export function appleConfigFromEnv(): AppleConfig {
  const rawAppId = Deno.env.get("APPLE_APP_APPLE_ID")?.trim();
  const allowXcode = Deno.env.get("APPLE_ALLOW_XCODE_TRANSACTIONS") === "true" &&
    Deno.env.get("DALIL_ENV") !== "production";
  return {
    bundleId: requireEnv("APPLE_BUNDLE_ID"),
    appAppleId: rawAppId ? Number(rawAppId) : null,
    allowXcode,
  };
}

function acceptedEnvironments(config: AppleConfig): Set<string> {
  const environments = new Set(["Sandbox"]);
  if (config.appAppleId !== null && Number.isFinite(config.appAppleId)) environments.add("Production");
  if (config.allowXcode) environments.add("Xcode");
  return environments;
}

// MARK: - Bytes

function base64ToBytes(b64: string): Uint8Array {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer), (b) => b.toString(16).padStart(2, "0")).join("");
}

function bytesEqual(a: ArrayBuffer, b: ArrayBuffer): boolean {
  const x = new Uint8Array(a);
  const y = new Uint8Array(b);
  return x.length === y.length && x.every((value, i) => value === y[i]);
}

function pemFromBase64Der(b64: string): string {
  return `-----BEGIN CERTIFICATE-----\n${(b64.match(/.{1,64}/g) ?? []).join("\n")}\n-----END CERTIFICATE-----`;
}

// MARK: - Chain

let pinnedRoot: Promise<x509.X509Certificate> | null = null;

/** Apple Root CA - G3, refusing to run if the embedded certificate was tampered with. */
function appleRoot(): Promise<x509.X509Certificate> {
  pinnedRoot ??= (async () => {
    const root = new x509.X509Certificate(APPLE_ROOT_CA_G3_PEM);
    const fingerprint = toHex(await crypto.subtle.digest("SHA-256", root.rawData));
    if (fingerprint !== APPLE_ROOT_CA_G3_SHA256) {
      throw new Error(`Apple root certificate fingerprint mismatch (${fingerprint})`);
    }
    return root;
  })();
  return pinnedRoot;
}

type Json = Record<string, unknown>;

function unverifiedPayload(jws: string): Json {
  try {
    return decodeJwt(jws) as Json;
  } catch {
    throw new AppleVerificationError("INVALID_JWT_FORMAT");
  }
}

function effectiveDate(claims: Json): Date {
  const signed = claims.signedDate;
  return typeof signed === "number" && Number.isFinite(signed) ? new Date(signed) : new Date();
}

function checkValidity(cert: x509.X509Certificate, at: Date): void {
  if (at < cert.notBefore || at > cert.notAfter) throw new AppleVerificationError("CERTIFICATE_EXPIRED");
}

async function verifySignedData(jws: string, environment: string, at: Date): Promise<Json> {
  // Xcode StoreKit testing transactions are signed by a local certificate, not by Apple.
  if (environment === "Xcode") return unverifiedPayload(jws);

  let header: ReturnType<typeof decodeProtectedHeader>;
  try {
    header = decodeProtectedHeader(jws);
  } catch {
    throw new AppleVerificationError("INVALID_JWT_FORMAT");
  }
  if (header.alg !== "ES256") throw new AppleVerificationError("INVALID_JWT_FORMAT");
  const x5c = header.x5c;
  if (!Array.isArray(x5c) || x5c.length !== 3 || !x5c.every((c) => typeof c === "string")) {
    throw new AppleVerificationError("INVALID_CHAIN_LENGTH");
  }

  let leaf: x509.X509Certificate;
  let intermediate: x509.X509Certificate;
  let presentedRoot: x509.X509Certificate;
  try {
    leaf = new x509.X509Certificate(base64ToBytes(x5c[0]));
    intermediate = new x509.X509Certificate(base64ToBytes(x5c[1]));
    presentedRoot = new x509.X509Certificate(base64ToBytes(x5c[2]));
  } catch {
    throw new AppleVerificationError("INVALID_CERTIFICATE");
  }
  const root = await appleRoot();
  if (!bytesEqual(presentedRoot.rawData, root.rawData)) throw new AppleVerificationError("INVALID_CERTIFICATE");
  if (!leaf.getExtension(OID_APPLE_LEAF) || !intermediate.getExtension(OID_APPLE_INTERMEDIATE)) {
    throw new AppleVerificationError("INVALID_CERTIFICATE");
  }
  const constraints = intermediate.getExtension(x509.BasicConstraintsExtension);
  if (!constraints?.ca) throw new AppleVerificationError("INVALID_CERTIFICATE");
  checkValidity(root, at);
  checkValidity(intermediate, at);
  checkValidity(leaf, at);
  const intermediateOk = await intermediate.verify({ publicKey: root.publicKey, signatureOnly: true });
  const leafOk = await leaf.verify({ publicKey: intermediate.publicKey, signatureOnly: true });
  if (!intermediateOk || !leafOk) throw new AppleVerificationError("VERIFICATION_FAILURE");

  try {
    const key = await importX509(pemFromBase64Der(x5c[0]), "ES256");
    const { payload } = await compactVerify(jws, key);
    return JSON.parse(new TextDecoder().decode(payload)) as Json;
  } catch {
    throw new AppleVerificationError("VERIFICATION_FAILURE");
  }
}

// MARK: - Transactions

/** Decoded fields the database needs (dates as ISO-8601 strings). */
export interface VerifiedTransaction {
  originalTransactionId: string;
  transactionId: string;
  bundleId: string;
  productId: string;
  purchaseDate: string;
  originalPurchaseDate: string;
  expiresDate?: string;
  revocationDate?: string;
  appAccountToken?: string;
  environment: string;
}

function isoFromMillis(value: unknown): string | undefined {
  return typeof value === "number" && Number.isFinite(value) ? new Date(value).toISOString() : undefined;
}

function asId(value: unknown): string | undefined {
  if (typeof value === "string" && value.length > 0) return value;
  if (typeof value === "number" && Number.isFinite(value)) return String(value);
  return undefined;
}

export async function verifyTransaction(jws: string, config: AppleConfig): Promise<VerifiedTransaction> {
  const claims = unverifiedPayload(jws);
  const environment = typeof claims.environment === "string" ? claims.environment : "";
  if (!acceptedEnvironments(config).has(environment)) {
    throw new AppleVerificationError(`ENVIRONMENT_NOT_ACCEPTED(${environment || "-"})`);
  }
  const payload = await verifySignedData(jws, environment, effectiveDate(claims));
  if (payload.environment !== environment) throw new AppleVerificationError("INVALID_ENVIRONMENT");
  if (payload.bundleId !== config.bundleId) throw new AppleVerificationError("INVALID_APP_IDENTIFIER");

  const originalTransactionId = asId(payload.originalTransactionId);
  const transactionId = asId(payload.transactionId);
  const productId = asId(payload.productId);
  const purchaseDate = isoFromMillis(payload.purchaseDate);
  if (!originalTransactionId || !transactionId || !productId || !purchaseDate) {
    throw new AppleVerificationError("MISSING_FIELDS");
  }
  return {
    originalTransactionId,
    transactionId,
    bundleId: config.bundleId,
    productId,
    purchaseDate,
    originalPurchaseDate: isoFromMillis(payload.originalPurchaseDate) ?? purchaseDate,
    expiresDate: isoFromMillis(payload.expiresDate),
    revocationDate: isoFromMillis(payload.revocationDate),
    appAccountToken: typeof payload.appAccountToken === "string" ? payload.appAccountToken.toLowerCase() : undefined,
    environment,
  };
}

// MARK: - Server Notifications v2

export interface VerifiedNotification {
  notificationUUID: string;
  notificationType: string;
  subtype: string | null;
  transaction: VerifiedTransaction | null;
  payload: Json;
}

export async function verifyNotification(signedPayload: string, config: AppleConfig): Promise<VerifiedNotification> {
  const claims = unverifiedPayload(signedPayload);
  const data = (claims.data ?? claims.summary) as Json | undefined;
  const environment = typeof data?.environment === "string" ? data.environment : "";
  if (!acceptedEnvironments(config).has(environment)) {
    throw new AppleVerificationError(`ENVIRONMENT_NOT_ACCEPTED(${environment || "-"})`);
  }
  const payload = await verifySignedData(signedPayload, environment, effectiveDate(claims));
  const verifiedData = (payload.data ?? payload.summary) as Json | undefined;
  if (!verifiedData || verifiedData.environment !== environment) throw new AppleVerificationError("INVALID_ENVIRONMENT");
  if (verifiedData.bundleId !== config.bundleId) throw new AppleVerificationError("INVALID_APP_IDENTIFIER");
  if (environment === "Production" && config.appAppleId !== null && Number(verifiedData.appAppleId) !== config.appAppleId) {
    throw new AppleVerificationError("INVALID_APP_IDENTIFIER");
  }
  const notificationUUID = asId(payload.notificationUUID);
  const notificationType = asId(payload.notificationType);
  if (!notificationUUID || !notificationType) throw new AppleVerificationError("MISSING_FIELDS");

  const signedTransaction = typeof verifiedData.signedTransactionInfo === "string"
    ? verifiedData.signedTransactionInfo
    : null;
  return {
    notificationUUID,
    notificationType,
    subtype: asId(payload.subtype) ?? null,
    transaction: signedTransaction ? await verifyTransaction(signedTransaction, config) : null,
    payload,
  };
}
