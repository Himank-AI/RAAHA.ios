export const MAX_REQUEST_BODY_BYTES = 4096;
export const DEFAULT_CAPABILITY_TOKEN_TTL_SECONDS = 900; // 15 minutes
export const DEFAULT_JWKS_CACHE_TTL_MS = 300_000; // 5 minutes
export const DEFAULT_BURST_LIMIT_PER_MINUTE = 100;

export const PLACE_ID_REGEX = /^[A-Za-z0-9_-]{10,200}$/;
export const PHOTO_NAME_REGEX = /^places\/[A-Za-z0-9_-]{10,200}\/photos\/[A-Za-z0-9_-]{10,500}$/;
export const ALLOWED_IMAGE_MIMES = new Set(["image/jpeg", "image/png", "image/webp"]);
const ALLOWED_PHOTO_CDN_SUFFIXES = [".googleusercontent.com", ".ggpht.com"];

export class PayloadTooLargeError extends Error {
  constructor(message = "Request payload too large.") {
    super(message);
    this.name = "PayloadTooLargeError";
  }
}

export class InvalidBodyError extends Error {
  constructor(message = "Unable to read request body.") {
    super(message);
    this.name = "InvalidBodyError";
  }
}

export async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export function isAllowedGooglePhotoCDNUrl(rawUri: string): URL | null {
  let parsed: URL;
  try {
    parsed = new URL(rawUri);
  } catch {
    return null;
  }
  if (parsed.protocol !== "https:" || parsed.username || parsed.password) {
    return null;
  }
  const host = parsed.hostname.toLowerCase();
  const isGoogleCDN = ALLOWED_PHOTO_CDN_SUFFIXES.some(
    (suffix) => host === suffix.slice(1) || host.endsWith(suffix),
  );
  return isGoogleCDN ? parsed : null;
}

/**
 * Reads a request stream strictly up to `maxBytes` bytes.
 * Cancels the underlying reader immediately once accumulated bytes exceed `maxBytes`,
 * defending against omitted (`Transfer-Encoding: chunked`) or falsified `Content-Length` headers.
 */
export async function readBoundedBody(
  req: Request,
  maxBytes = MAX_REQUEST_BODY_BYTES,
): Promise<string> {
  const rawContentLength = req.headers.get("content-length");
  if (rawContentLength !== null) {
    const parsedLength = Number.parseInt(rawContentLength.trim(), 10);
    if (Number.isFinite(parsedLength) && parsedLength > maxBytes) {
      await cancelBodyQuietly(req.body);
      throw new PayloadTooLargeError();
    }
  }

  if (!req.body) {
    return "";
  }

  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  let completed = false;

  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) {
        completed = true;
        break;
      }
      if (!value || value.byteLength === 0) {
        continue;
      }
      totalBytes += value.byteLength;
      if (totalBytes > maxBytes) {
        throw new PayloadTooLargeError();
      }
      chunks.push(value);
    }
  } catch (err) {
    if (err instanceof PayloadTooLargeError) {
      throw err;
    }
    throw new InvalidBodyError("Unable to read request body.");
  } finally {
    if (!completed) {
      try {
        await reader.cancel();
      } catch {
        // Ignore stream cancellation cleanup failures.
      }
    }
  }

  const combined = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(combined);
  } catch {
    throw new InvalidBodyError("Request body must be valid UTF-8 JSON.");
  }
}

async function cancelBodyQuietly(body: ReadableStream<Uint8Array> | null): Promise<void> {
  if (!body) return;
  try {
    await body.cancel();
  } catch {
    // Ignore cancellation cleanup failures.
  }
}

export function constantTimeEqual(a: string, b: string): boolean {
  const aBytes = new TextEncoder().encode(a);
  const bBytes = new TextEncoder().encode(b);
  const maxLen = Math.max(aBytes.length, bBytes.length);
  let diff = aBytes.length ^ bBytes.length;
  for (let i = 0; i < maxLen; i++) {
    const x = i < aBytes.length ? aBytes[i] : 0;
    const y = i < bBytes.length ? bBytes[i] : 0;
    diff |= x ^ y;
  }
  return diff === 0;
}

function toBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64Url(encoded: string): Uint8Array<ArrayBuffer> | null {
  if (!encoded || !/^[A-Za-z0-9_-]+$/.test(encoded)) return null;
  const padded = encoded.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - (encoded.length % 4)) % 4);
  try {
    const binary = atob(padded);
    const out = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      out[i] = binary.charCodeAt(i);
    }
    return out;
  } catch {
    return null;
  }
}

interface JWTHeader {
  alg?: string;
  kid?: string;
  typ?: string;
}

interface JWTPayload {
  sub?: unknown;
  role?: unknown;
  aud?: unknown;
  iss?: unknown;
  exp?: unknown;
  nbf?: unknown;
}

export interface JWKSCacheState {
  keys: JsonWebKey[];
  fetchedAtMs: number;
}

export interface AuthVerificationContext {
  getEnv: (name: string) => string | undefined;
  fetchFn: (input: string, init?: RequestInit) => Promise<Response>;
  nowMs: () => number;
  jwksCache?: JWKSCacheState | null;
  setJwksCache?: (next: JWKSCacheState) => void;
}

export type ClientAuthResult =
  | { ok: true; userId: string }
  | { ok: false; status: 401 | 503; code: string; message: string };

let sharedJwksCache: JWKSCacheState | null = null;

function parseJsonSegment<T>(b64url: string): T | null {
  const bytes = fromBase64Url(b64url);
  if (!bytes) return null;
  try {
    const text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    const parsed = JSON.parse(text);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? (parsed as T) : null;
  } catch {
    return null;
  }
}

function normalizeSupabaseIssuer(supabaseUrl: string): string | null {
  try {
    const parsed = new URL(supabaseUrl);
    return `${parsed.origin}/auth/v1`;
  } catch {
    return null;
  }
}

function hasValidAudience(audClaim: unknown, expectedAudience: string): boolean {
  if (typeof audClaim === "string") {
    return constantTimeEqual(audClaim.trim(), expectedAudience);
  }
  if (Array.isArray(audClaim)) {
    return audClaim.some(
      (entry) => typeof entry === "string" && constantTimeEqual(entry.trim(), expectedAudience),
    );
  }
  return false;
}

async function verifyHS256(signingInput: string, sigBytes: Uint8Array<ArrayBuffer>, secret: string): Promise<boolean> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  return await crypto.subtle.verify(
    "HMAC",
    key,
    sigBytes,
    new TextEncoder().encode(signingInput),
  );
}

async function verifyWithPublicJWK(
  alg: "ES256" | "RS256",
  signingInput: string,
  sigBytes: Uint8Array<ArrayBuffer>,
  jwk: JsonWebKey,
): Promise<boolean> {
  try {
    if (alg === "ES256") {
      if (sigBytes.length !== 64) return false;
      const key = await crypto.subtle.importKey(
        "jwk",
        jwk,
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["verify"],
      );
      return await crypto.subtle.verify(
        { name: "ECDSA", hash: "SHA-256" },
        key,
        sigBytes,
        new TextEncoder().encode(signingInput),
      );
    }

    const key = await crypto.subtle.importKey(
      "jwk",
      jwk,
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"],
    );
    return await crypto.subtle.verify(
      { name: "RSASSA-PKCS1-v1_5" },
      key,
      sigBytes,
      new TextEncoder().encode(signingInput),
    );
  } catch {
    return false;
  }
}

async function loadJWKSKeys(
  supabaseUrl: string,
  ctx: AuthVerificationContext,
  forceRefresh = false,
): Promise<JsonWebKey[] | null> {
  const now = ctx.nowMs();
  const currentCache = ctx.jwksCache !== undefined ? ctx.jwksCache : sharedJwksCache;
  if (!forceRefresh && currentCache && now - currentCache.fetchedAtMs < DEFAULT_JWKS_CACHE_TTL_MS) {
    return currentCache.keys;
  }

  let parsedBase: URL;
  try {
    parsedBase = new URL(supabaseUrl);
  } catch {
    return null;
  }

  const jwksUrl = `${parsedBase.origin}/auth/v1/.well-known/jwks.json`;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 4000);
  try {
    const res = await ctx.fetchFn(jwksUrl, {
      method: "GET",
      headers: { Accept: "application/json" },
      redirect: "error",
      signal: controller.signal,
    });
    if (!res.ok) {
      await cancelBodyQuietly(res.body);
      return null;
    }
    const body = (await res.json()) as { keys?: JsonWebKey[] };
    const keys = Array.isArray(body?.keys) ? body.keys : [];
    const nextCache: JWKSCacheState = { keys, fetchedAtMs: now };
    if (ctx.setJwksCache) {
      ctx.setJwksCache(nextCache);
    } else {
      sharedJwksCache = nextCache;
    }
    return keys;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function verifyViaSupabaseAuthUserEndpoint(
  supabaseUrl: string,
  bearerToken: string,
  apiKey: string,
  expectedSub: string,
  ctx: AuthVerificationContext,
): Promise<boolean> {
  let parsedBase: URL;
  try {
    parsedBase = new URL(supabaseUrl);
  } catch {
    return false;
  }

  const userUrl = `${parsedBase.origin}/auth/v1/user`;
  const authApiKey = ctx.getEnv("SUPABASE_SERVICE_ROLE_KEY")?.trim() || apiKey;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 4000);
  try {
    const res = await ctx.fetchFn(userUrl, {
      method: "GET",
      headers: {
        apikey: authApiKey,
        Authorization: `Bearer ${bearerToken}`,
        Accept: "application/json",
      },
      redirect: "error",
      signal: controller.signal,
    });
    if (!res.ok) {
      await cancelBodyQuietly(res.body);
      return false;
    }
    const userJson = (await res.json()) as { id?: unknown };
    return typeof userJson?.id === "string" && constantTimeEqual(userJson.id.trim(), expectedSub);
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Cryptographically verifies authenticated Supabase user/anonymous session JWTs.
 *
 * Security invariants:
 * - Never treats static `apikey` (`sb_publishable_*` / `anon`) as proof of user identity.
 * - Never accepts unverified 3-segment JWT-shaped strings.
 * - Requires `role === "authenticated"` and non-empty `sub` claim (rejecting static `anon` keys).
 * - Verifies signature via `SUPABASE_JWT_SECRET` (HS256), WebCrypto JWKS / `SUPABASE_JWT_PUBLIC_JWK`
 *   (ES256/RS256), or live `/auth/v1/user` verification when `SUPABASE_URL` is set.
 */
export async function validateClientAuth(
  req: Request,
  ctx: AuthVerificationContext,
): Promise<ClientAuthResult> {
  const apiKey = req.headers.get("apikey")?.trim() ?? "";
  const authHeader = req.headers.get("authorization")?.trim() ?? "";
  const bearerToken = authHeader.toLowerCase().startsWith("bearer ")
    ? authHeader.slice(7).trim()
    : "";

  if (!apiKey) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Missing project apikey header.",
    };
  }

  // Validate optional explicit client API key allowlist (project identifier check only).
  const configuredKeysRaw = ctx.getEnv("RAAHA_ALLOWED_CLIENT_KEYS")?.trim();
  if (configuredKeysRaw) {
    const allowedKeys = configuredKeysRaw
      .split(",")
      .map((k) => k.trim())
      .filter((k) => k.length > 0);
    if (allowedKeys.length > 0 && !allowedKeys.some((expected) => constantTimeEqual(apiKey, expected))) {
      return {
        ok: false,
        status: 401,
        code: "unauthorized",
        message: "Invalid client API key.",
      };
    }
  }

  if (!bearerToken) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Missing authenticated Bearer session JWT.",
    };
  }

  // Reject placing publishable/secret keys into Authorization Bearer.
  if (bearerToken.startsWith("sb_publishable_") || bearerToken.startsWith("sb_secret_")) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Publishable keys must be sent in apikey, not Authorization Bearer.",
    };
  }

  const segments = bearerToken.split(".");
  if (segments.length !== 3 || segments.some((s) => s.length === 0)) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Malformed Bearer session JWT.",
    };
  }

  const [headerB64, payloadB64, sigB64] = segments;
  const header = parseJsonSegment<JWTHeader>(headerB64);
  const payload = parseJsonSegment<JWTPayload>(payloadB64);
  const sigBytes = fromBase64Url(sigB64);

  if (!header || !payload || !sigBytes) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Malformed session JWT.",
    };
  }

  const alg = header.alg;
  if (alg !== "HS256" && alg !== "ES256" && alg !== "RS256") {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Unsupported session JWT algorithm.",
    };
  }

  const sub = typeof payload.sub === "string" ? payload.sub.trim() : "";
  const role = typeof payload.role === "string" ? payload.role.trim() : "";
  if (!sub || role !== "authenticated") {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Authenticated user session is required.",
    };
  }

  const expectedAudience = ctx.getEnv("SUPABASE_JWT_AUDIENCE")?.trim() || "authenticated";
  if (!hasValidAudience(payload.aud, expectedAudience)) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Invalid session JWT audience.",
    };
  }

  const nowSeconds = Math.floor(ctx.nowMs() / 1000);
  if (typeof payload.exp !== "number" || !Number.isFinite(payload.exp) || payload.exp <= nowSeconds) {
    return {
      ok: false,
      status: 401,
      code: "unauthorized",
      message: "Session JWT has expired.",
    };
  }

  if (payload.nbf !== undefined) {
    if (typeof payload.nbf !== "number" || !Number.isFinite(payload.nbf) || payload.nbf > nowSeconds + 30) {
      return {
        ok: false,
        status: 401,
        code: "unauthorized",
        message: "Session JWT is not yet valid.",
      };
    }
  }

  const supabaseUrl = ctx.getEnv("SUPABASE_URL")?.trim() ?? "";
  // Supabase CLI skips custom `SUPABASE_*` keys in `--env-file` / `secrets set`, so local Docker
  // passes `RAAHA_JWT_ISSUER` (with `SUPABASE_JWT_ISSUER` supported when injected directly).
  const explicitIssuer =
    ctx.getEnv("RAAHA_JWT_ISSUER")?.trim() ||
    ctx.getEnv("SUPABASE_JWT_ISSUER")?.trim() ||
    "";
  if (explicitIssuer || supabaseUrl) {
    const expectedIssuer = explicitIssuer || normalizeSupabaseIssuer(supabaseUrl);
    const actualIssuer = typeof payload.iss === "string" ? payload.iss.trim() : "";
    if (!expectedIssuer || !constantTimeEqual(actualIssuer, expectedIssuer)) {
      return {
        ok: false,
        status: 401,
        code: "unauthorized",
        message: "Invalid session JWT issuer.",
      };
    }
  }

  const signingInput = `${headerB64}.${payloadB64}`;

  if (alg === "HS256") {
    const jwtSecret = ctx.getEnv("SUPABASE_JWT_SECRET")?.trim();
    if (jwtSecret) {
      const valid = await verifyHS256(signingInput, sigBytes, jwtSecret);
      if (!valid) {
        return {
          ok: false,
          status: 401,
          code: "unauthorized",
          message: "Invalid session JWT signature.",
        };
      }
      return { ok: true, userId: sub };
    }

    if (supabaseUrl) {
      const verified = await verifyViaSupabaseAuthUserEndpoint(supabaseUrl, bearerToken, apiKey, sub, ctx);
      if (!verified) {
        return {
          ok: false,
          status: 401,
          code: "unauthorized",
          message: "Session JWT could not be verified.",
        };
      }
      return { ok: true, userId: sub };
    }

    return {
      ok: false,
      status: 503,
      code: "proxy_unconfigured",
      message: "JWT verification is not configured.",
    };
  }

  // Asymmetric ES256 / RS256 verification via pinned JWK or SUPABASE_URL JWKS endpoint.
  const inlineJwkRaw = ctx.getEnv("SUPABASE_JWT_PUBLIC_JWK")?.trim();
  const candidateKeys: JsonWebKey[] = [];

  if (inlineJwkRaw) {
    try {
      const parsed = JSON.parse(inlineJwkRaw) as JsonWebKey & { keys?: JsonWebKey[] };
      if (Array.isArray(parsed?.keys)) {
        candidateKeys.push(...parsed.keys);
      } else if (parsed && typeof parsed === "object") {
        candidateKeys.push(parsed);
      }
    } catch {
      return {
        ok: false,
        status: 503,
        code: "proxy_unconfigured",
        message: "Invalid JWT verification key configuration.",
      };
    }
  }

  if (candidateKeys.length === 0 && supabaseUrl) {
    const cached = await loadJWKSKeys(supabaseUrl, ctx, false);
    if (cached) {
      candidateKeys.push(...cached);
    }
  }

  if (candidateKeys.length === 0 && !supabaseUrl) {
    return {
      ok: false,
      status: 503,
      code: "proxy_unconfigured",
      message: "JWT verification keys are not configured.",
    };
  }

  const pickKeys = (keys: JsonWebKey[]): JsonWebKey[] => {
    if (!header.kid) return keys;
    const byKid = keys.filter((k) => (k as { kid?: string }).kid === header.kid);
    return byKid;
  };

  let matching = pickKeys(candidateKeys);
  if (matching.length === 0 && supabaseUrl && !inlineJwkRaw) {
    const refreshed = await loadJWKSKeys(supabaseUrl, ctx, true);
    if (refreshed) {
      matching = pickKeys(refreshed);
    }
  }

  for (const key of matching) {
    if (await verifyWithPublicJWK(alg, signingInput, sigBytes, key)) {
      return { ok: true, userId: sub };
    }
  }

  return {
    ok: false,
    status: 401,
    code: "unauthorized",
    message: "Invalid session JWT signature.",
  };
}

async function importHmacKey(secret: string): Promise<CryptoKey> {
  const keyBytes = new TextEncoder().encode(secret);
  return await crypto.subtle.importKey(
    "raw",
    keyBytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );
}

export function resolveCapabilitySigningSecret(
  getEnv: (name: string) => string | undefined,
): string | null {
  const dedicated = getEnv("PLACE_TOKEN_SECRET")?.trim();
  if (dedicated) return `place-token-v2:${dedicated}`;
  const rateSalt = getEnv("RATE_LIMIT_SALT")?.trim();
  if (rateSalt) return `place-token-derived-v2:${rateSalt}`;
  return null;
}

/**
 * Mints an HMAC-SHA256 capability token strictly bound to:
 * - action kind ("details" | "photo")
 * - resource subject (`placeId` or `photoName`)
 * - authenticated client identity (`userSub`, hashed to fixed-width hex)
 * - 15-minute expiration timestamp
 */
export async function mintCapabilityToken(
  kind: "details" | "photo",
  subject: string,
  userSub: string,
  secret: string,
  nowMs = Date.now(),
  ttlSeconds = DEFAULT_CAPABILITY_TOKEN_TTL_SECONDS,
): Promise<string> {
  const normalizedSub = userSub.trim();
  if (!normalizedSub) {
    throw new Error("Cannot mint capability token without authenticated user identity.");
  }
  const exp = Math.floor(nowMs / 1000) + Math.max(1, Math.floor(ttlSeconds));
  const subHash = await sha256Hex(normalizedSub);
  const payload = `v2:${kind}:${subject}:${subHash}:${exp}`;
  const key = await importHmacKey(secret);
  const sig = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payload)),
  );
  return `${exp}.${toBase64Url(sig)}`;
}

export async function verifyCapabilityToken(
  token: string,
  expectedKind: "details" | "photo",
  expectedSubject: string,
  expectedUserSub: string,
  secret: string,
  nowMs = Date.now(),
): Promise<boolean> {
  const normalizedSub = expectedUserSub.trim();
  if (!token || typeof token !== "string" || !normalizedSub) return false;

  const parts = token.trim().split(".");
  if (parts.length !== 2) return false;

  const [expRaw, sigRaw] = parts;
  if (!/^\d{1,12}$/.test(expRaw)) return false;

  const exp = Number.parseInt(expRaw, 10);
  const nowSeconds = Math.floor(nowMs / 1000);
  if (!Number.isFinite(exp) || exp < nowSeconds) {
    return false;
  }

  const sigBytes = fromBase64Url(sigRaw);
  if (!sigBytes || sigBytes.length !== 32) {
    return false;
  }

  const subHash = await sha256Hex(normalizedSub);
  const payload = `v2:${expectedKind}:${expectedSubject}:${subHash}:${exp}`;
  const key = await importHmacKey(secret);
  const expectedSig = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payload)),
  );
  return constantTimeEqual(toBase64Url(sigBytes), toBase64Url(expectedSig));
}

/**
 * Inexpensive isolate-scoped per-client burst throttle protecting validation/DB paths
 * against abusive floods without touching Postgres or consuming shared daily quota.
 */
export class ClientBurstLimiter {
  private readonly windows = new Map<string, { windowStartMs: number; count: number }>();
  private readonly maxPerWindow: number;
  private readonly windowMs: number;
  private readonly maxTrackedKeys: number;

  constructor(
    maxPerWindow = DEFAULT_BURST_LIMIT_PER_MINUTE,
    windowMs = 60_000,
    maxTrackedKeys = 2048,
  ) {
    this.maxPerWindow = maxPerWindow;
    this.windowMs = windowMs;
    this.maxTrackedKeys = maxTrackedKeys;
  }

  check(key: string, nowMs: number): { allowed: true } | { allowed: false; retryAfterSeconds: number } {
    const existing = this.windows.get(key);
    if (!existing || nowMs - existing.windowStartMs >= this.windowMs) {
      if (this.windows.size >= this.maxTrackedKeys) {
        const oldestKey = this.windows.keys().next().value;
        if (oldestKey !== undefined) {
          this.windows.delete(oldestKey);
        }
      }
      this.windows.set(key, { windowStartMs: nowMs, count: 1 });
      return { allowed: true };
    }

    existing.count += 1;
    // Refresh insertion order for bounded LRU eviction.
    this.windows.delete(key);
    this.windows.set(key, existing);

    if (existing.count > this.maxPerWindow) {
      const remainingMs = Math.max(1000, this.windowMs - (nowMs - existing.windowStartMs));
      return { allowed: false, retryAfterSeconds: Math.ceil(remainingMs / 1000) };
    }

    return { allowed: true };
  }
}
