import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import {
  CHENNAI_BOUNDARY_POLYGON,
  CHENNAI_BOUNDING_BOX,
  computeSafeNearbyRadiusMeters,
  containsCoordinateInChennaiPolygon,
  haversineMeters,
  isExcludedByAdministrativeMetadata,
} from "./chennaiRestrictions.ts";
import { handlePlacesProxyRequest, type ProxyDependencies } from "./handler.ts";
import {
  extractTrustedClientIP,
  type RateLimitClientLike,
  RateLimiterCoordinator,
  type RateLimitPoolLike,
} from "./rateLimiterCore.ts";
import { ClientBurstLimiter, MAX_REQUEST_BODY_BYTES, verifyCapabilityToken } from "./security.ts";

const TEST_JWT_SECRET = "test-supabase-hs256-jwt-secret-min-32-bytes";
const TEST_PUBLISHABLE_KEY = "sb_publishable_valid_test_key";
const TEST_SUPABASE_URL = "https://example.supabase.co";

function toBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function encodeJsonB64(value: unknown): string {
  return toBase64Url(new TextEncoder().encode(JSON.stringify(value)));
}

async function signHS256JWT(
  claims: Record<string, unknown>,
  secret = TEST_JWT_SECRET,
): Promise<string> {
  const headerB64 = encodeJsonB64({ alg: "HS256", typ: "JWT" });
  const payloadB64 = encodeJsonB64(claims);
  const signingInput = `${headerB64}.${payloadB64}`;
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(signingInput)),
  );
  return `${signingInput}.${toBase64Url(sig)}`;
}

async function generateES256Fixture(
  userSub = "anon-user-es256-1",
  exp = 1_800_000_000,
  overrides: { iss?: unknown; aud?: unknown; role?: string; sub?: string } = {},
) {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  );
  const publicJwk = (await crypto.subtle.exportKey("jwk", pair.publicKey)) as JsonWebKey & {
    kid?: string;
    alg?: string;
    use?: string;
  };
  publicJwk.kid = "test-es256-kid-1";
  publicJwk.alg = "ES256";
  publicJwk.use = "sig";

  const signClaims = async (claimOverrides: Record<string, unknown> = {}) => {
    const headerB64 = encodeJsonB64({ alg: "ES256", typ: "JWT", kid: "test-es256-kid-1" });
    const claims: Record<string, unknown> = {
      sub: overrides.sub ?? userSub,
      role: overrides.role ?? "authenticated",
      aud: overrides.aud !== undefined ? overrides.aud : "authenticated",
      is_anonymous: true,
      iss: overrides.iss !== undefined ? overrides.iss : `${TEST_SUPABASE_URL}/auth/v1`,
      exp,
      ...claimOverrides,
    };
    const payloadB64 = encodeJsonB64(claims);
    const signingInput = `${headerB64}.${payloadB64}`;
    const sig = new Uint8Array(
      await crypto.subtle.sign(
        { name: "ECDSA", hash: "SHA-256" },
        pair.privateKey,
        new TextEncoder().encode(signingInput),
      ),
    );
    return `${signingInput}.${toBase64Url(sig)}`;
  };

  return {
    jwt: await signClaims(),
    signClaims,
    jwksPayload: { keys: [publicJwk] },
  };
}

const DEFAULT_USER_JWT = await signHS256JWT({
  sub: "anon-user-default-uuid",
  role: "authenticated",
  aud: "authenticated",
  is_anonymous: true,
  iss: `${TEST_SUPABASE_URL}/auth/v1`,
  exp: 1_800_000_000,
});

function makeEnv(overrides: Record<string, string | undefined> = {}) {
  const values: Record<string, string | undefined> = {
    GOOGLE_PLACES_API_KEY: "test-google-key-not-real",
    RATE_LIMIT_SALT: "test-rate-limit-salt-32bytes-minimum",
    PLACE_TOKEN_SECRET: "test-place-token-secret-32bytes",
    SUPABASE_DB_URL: "postgresql://postgres:postgres@localhost:5432/postgres",
    SUPABASE_URL: TEST_SUPABASE_URL,
    SUPABASE_JWT_SECRET: TEST_JWT_SECRET,
    RAAHA_ALLOWED_CLIENT_KEYS: `${TEST_PUBLISHABLE_KEY},eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.sig`,
    ...overrides,
  };
  return (name: string) => values[name];
}

function makeDeps(options: {
  env?: Record<string, string | undefined>;
  fetchFn?: ProxyDependencies["fetchFn"];
  checkRateLimit?: ProxyDependencies["checkRateLimit"];
  nowMs?: () => number;
  burstLimiter?: ClientBurstLimiter;
} = {}): ProxyDependencies {
  return {
    getEnv: makeEnv(options.env),
    checkRateLimit: options.checkRateLimit ?? (async () => ({ status: "ok", remaining: 19 })),
    fetchFn: options.fetchFn ?? (async () => {
      throw new Error("Unexpected upstream fetchFn call in test");
    }),
    nowMs: options.nowMs ?? (() => 1_700_000_000_000),
    burstLimiter: options.burstLimiter ?? new ClientBurstLimiter(10_000, 60_000),
    jwksCache: { current: null },
  };
}

function makePostRequest(
  body: string | ReadableStream<Uint8Array>,
  headers: Record<string, string> = {},
): Request {
  const baseHeaders: Record<string, string> = {
    "content-type": "application/json",
    apikey: TEST_PUBLISHABLE_KEY,
    authorization: `Bearer ${DEFAULT_USER_JWT}`,
    ...headers,
  };
  const init: RequestInit & { duplex?: "half" } = {
    method: "POST",
    headers: baseHeaders,
    body,
  };
  if (typeof body !== "string") {
    init.duplex = "half";
  }
  return new Request(`${TEST_SUPABASE_URL}/functions/v1/places-proxy`, init);
}

test("A1: 4 KB streaming cap cancels oversized chunked body without Content-Length", async () => {
  let chunksPulled = 0;
  let streamCancelled = false;

  const stream = new ReadableStream<Uint8Array>(
    {
      pull(controller) {
        chunksPulled += 1;
        controller.enqueue(new Uint8Array(2048).fill(97));
      },
      cancel() {
        streamCancelled = true;
      },
    },
    { highWaterMark: 0 },
  );

  const res = await handlePlacesProxyRequest(makePostRequest(stream), makeDeps());

  assert.equal(res.status, 413);
  const json = await res.json();
  assert.equal(json.error.code, "payload_too_large");
  assert.equal(streamCancelled, true, "Stream reader must be cancelled immediately on > 4 KB");
  assert.equal(chunksPulled, 3, "Should stop immediately at chunk 3 (6 KB > 4 KB)");
});

test("A2: 4 KB streaming cap rejects falsified small Content-Length header when stream exceeds 4 KB", async () => {
  let streamCancelled = false;
  let pulled = 0;
  const stream = new ReadableStream<Uint8Array>(
    {
      pull(controller) {
        pulled += 1;
        controller.enqueue(new Uint8Array(3000).fill(98));
      },
      cancel() {
        streamCancelled = true;
      },
    },
    { highWaterMark: 0 },
  );

  const res = await handlePlacesProxyRequest(makePostRequest(stream, { "content-length": "10" }), makeDeps());

  assert.equal(res.status, 413);
  assert.equal(streamCancelled, true);
  assert.equal(pulled, 2);
});

test("A3: Oversized Content-Length rejects with 413 upfront and exact 4096-byte JSON succeeds", async () => {
  const oversizeRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "search", query: "x" }), { "content-length": "99999" }),
    makeDeps(),
  );
  assert.equal(oversizeRes.status, 413);

  const prefix = '{"action":"search","query":"';
  const suffix = '"}';
  const padLen = MAX_REQUEST_BODY_BYTES - prefix.length - suffix.length;
  const exact4KB = `${prefix}${"a".repeat(padLen)}${suffix}`;
  assert.equal(new TextEncoder().encode(exact4KB).length, 4096);

  const exactRes = await handlePlacesProxyRequest(makePostRequest(exact4KB), makeDeps());
  assert.equal(exactRes.status, 501);
});

test("B1: Nearby mints client-bound HMAC detailsToken -> Details verifies -> Photo verifies photoToken", async () => {
  const upstreamCalls: string[] = [];
  const deps = makeDeps({
    fetchFn: async (input) => {
      upstreamCalls.push(input);
      if (input.includes("places:searchNearby")) {
        return new Response(JSON.stringify({
          places: [{
            id: "ChIJNearbyValid01",
            displayName: { text: "T. Nagar Filter Coffee" },
            primaryType: "cafe",
            types: ["cafe"],
            shortFormattedAddress: "T. Nagar, Chennai",
            addressComponents: [{ types: ["sublocality_level_1"], longText: "T. Nagar" }],
            location: { latitude: 13.0418, longitude: 80.2341 },
            businessStatus: "OPERATIONAL",
            googleMapsUri: "https://maps.google.com/?cid=1",
          }],
        }), { status: 200, headers: { "content-type": "application/json" } });
      }
      if (input.includes("/media?")) {
        return new Response(JSON.stringify({
          photoUri: "https://lh3.googleusercontent.com/places/mock-cdn-image",
        }), { status: 200, headers: { "content-type": "application/json" } });
      }
      if (input.includes("/v1/places/ChIJNearbyValid01")) {
        return new Response(JSON.stringify({
          id: "ChIJNearbyValid01",
          displayName: { text: "T. Nagar Filter Coffee" },
          primaryType: "cafe",
          types: ["cafe"],
          shortFormattedAddress: "T. Nagar, Chennai",
          location: { latitude: 13.0418, longitude: 80.2341 },
          photos: [{
            name: "places/ChIJNearbyValid01/photos/PhotoRef1234567890",
            authorAttributions: [{ displayName: "Asha", uri: "https://maps.google.com/a" }],
          }],
        }), { status: 200, headers: { "content-type": "application/json" } });
      }
      if (input.startsWith("https://lh3.googleusercontent.com/")) {
        return new Response(new Uint8Array([0xff, 0xd8, 0xff, 0xe0]), {
          status: 200,
          headers: { "content-type": "image/jpeg" },
        });
      }
      throw new Error(`Unexpected URL: ${input}`);
    },
  });

  // 1. Nearby
  const nearbyRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({
      action: "nearby",
      center: { latitude: 13.0418, longitude: 80.2341 },
      radiusMeters: 3000,
      filter: "cafes",
    })),
    deps,
  );
  assert.equal(nearbyRes.status, 200);
  const detailsToken = (await nearbyRes.json()).places[0].detailsToken;
  assert.equal(typeof detailsToken, "string");

  // 2. Arbitrary Details WITHOUT token -> 403, zero Google calls
  const countBefore = upstreamCalls.length;
  const unauthDetails = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "details", placeId: "ChIJArbitraryPlace999" })),
    deps,
  );
  assert.equal(unauthDetails.status, 403);
  assert.equal((await unauthDetails.json()).error.code, "unauthorized_place_id");
  assert.equal(upstreamCalls.length, countBefore);

  // 3. Transferring valid detailsToken to a DIFFERENT placeId -> 403
  const swappedDetails = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({
      action: "details",
      placeId: "ChIJArbitraryPlace999",
      detailsToken,
    })),
    deps,
  );
  assert.equal(swappedDetails.status, 403);
  assert.equal(upstreamCalls.length, countBefore);

  // 4. Valid Details -> 200 + sub-bound photoToken minted
  const validDetailsRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({
      action: "details",
      placeId: "ChIJNearbyValid01",
      detailsToken,
    })),
    deps,
  );
  assert.equal(validDetailsRes.status, 200);
  const detailsJson = await validDetailsRes.json();
  const photoName = detailsJson.place.photo.name;
  const photoToken = detailsJson.place.photo.photoToken;

  // 5. Photo WITHOUT photoToken -> 403
  const countBeforePhoto = upstreamCalls.length;
  const unauthPhoto = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "photo", photoName })),
    deps,
  );
  assert.equal(unauthPhoto.status, 403);
  assert.equal(upstreamCalls.length, countBeforePhoto);

  // 6. Valid Photo -> 200 JPEG + no-store
  const validPhoto = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "photo", photoName, maxWidthPx: 800, photoToken })),
    deps,
  );
  assert.equal(validPhoto.status, 200);
  assert.equal(validPhoto.headers.get("content-type"), "image/jpeg");
  assert.match(validPhoto.headers.get("cache-control") ?? "", /no-store/);
});

test("B2: Cross-client capability token replay, resource substitution, tampering, and expiry all fail 403", async () => {
  let clock = 1_700_000_000_000;
  let rateLimitCalls = 0;

  const userAJWT = await signHS256JWT({
    sub: "anon-user-AAA",
    role: "authenticated",
    aud: "authenticated",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const userBJWT = await signHS256JWT({
    sub: "anon-user-BBB",
    role: "authenticated",
    aud: "authenticated",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });

  const deps = makeDeps({
    nowMs: () => clock,
    checkRateLimit: async () => {
      rateLimitCalls += 1;
      return { status: "ok", remaining: 19 };
    },
    fetchFn: async (input) => {
      if (input.includes("places:searchNearby")) {
        return new Response(JSON.stringify({
          places: [{
            id: "ChIJTimedPlace001",
            displayName: { text: "Marina View" },
            location: { latitude: 13.0418, longitude: 80.2341 },
          }],
        }), { status: 200, headers: { "content-type": "application/json" } });
      }
      return new Response(JSON.stringify({
        id: "ChIJTimedPlace001",
        displayName: { text: "Marina View" },
        location: { latitude: 13.0418, longitude: 80.2341 },
        photos: [{ name: "places/ChIJTimedPlace001/photos/PhotoValidRef0001" }],
      }), { status: 200, headers: { "content-type": "application/json" } });
    },
  });

  const nearbyRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${userAJWT}` },
    ),
    deps,
  );
  assert.equal(nearbyRes.status, 200);
  const { detailsToken } = (await nearbyRes.json()).places[0];

  const detailsResA = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "details", placeId: "ChIJTimedPlace001", detailsToken }),
      { authorization: `Bearer ${userAJWT}` },
    ),
    deps,
  );
  assert.equal(detailsResA.status, 200);
  const { name: photoName, photoToken } = (await detailsResA.json()).place.photo;
  const baselineRateCalls = rateLimitCalls;

  // 1. User B attempting cross-client replay of User A's detailsToken -> 403 and zero rate-limiter/DB hits
  const crossClientDetails = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "details", placeId: "ChIJTimedPlace001", detailsToken }),
      { authorization: `Bearer ${userBJWT}` },
    ),
    deps,
  );
  assert.equal(crossClientDetails.status, 403);

  // 2. User B attempting cross-client replay of User A's photoToken -> 403
  const crossClientPhoto = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "photo", photoName, photoToken }),
      { authorization: `Bearer ${userBJWT}` },
    ),
    deps,
  );
  assert.equal(crossClientPhoto.status, 403);

  // 3. Tampered signature -> 403
  const tamperedToken = detailsToken.slice(0, -1) + (detailsToken.endsWith("A") ? "B" : "A");
  const tamperedRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "details", placeId: "ChIJTimedPlace001", detailsToken: tamperedToken }),
      { authorization: `Bearer ${userAJWT}` },
    ),
    deps,
  );
  assert.equal(tamperedRes.status, 403);

  // 4. Kind substitution (using detailsToken in photo action) -> 403
  const kindSwapRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "photo", photoName, photoToken: detailsToken }),
      { authorization: `Bearer ${userAJWT}` },
    ),
    deps,
  );
  assert.equal(kindSwapRes.status, 403);

  assert.equal(rateLimitCalls, baselineRateCalls, "Rejected tokens must never hit rate limiter / daily quota");

  // 5. Expired token (> 15 min) for User A -> 403
  const secret = "place-token-v2:test-place-token-secret-32bytes";
  assert.equal(
    await verifyCapabilityToken(detailsToken, "details", "ChIJTimedPlace001", "anon-user-BBB", secret, clock),
    false,
  );
  clock += 20 * 60 * 1000;
  const expiredRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "details", placeId: "ChIJTimedPlace001", detailsToken }),
      { authorization: `Bearer ${userAJWT}` },
    ),
    deps,
  );
  assert.equal(expiredRes.status, 403);
});

test("Q1: Thousands of invalid/unauthorized Nearby, Details, and Photo requests NEVER consume global daily quota", async () => {
  const dailyConsumed = { nearby: 0, details: 0, photo: 0 };
  let upstreamCount = 0;

  const deps = makeDeps({
    // Default burst limiter tests both burst throttling on 1 IP and rotation across IPs.
    burstLimiter: new ClientBurstLimiter(100, 60_000),
    checkRateLimit: async (_req, action) => {
      dailyConsumed[action] += 1;
      return { status: "ok", remaining: 19 };
    },
    fetchFn: async () => {
      upstreamCount += 1;
      return new Response(JSON.stringify({
        places: [{
          id: "ChIJLegitPlace001",
          displayName: { text: "Kapaleeshwarar Temple" },
          location: { latitude: 13.0338, longitude: 80.2699 },
        }],
      }), { status: 200, headers: { "content-type": "application/json" } });
    },
  });

  // 2,500 invalid/out-of-Chennai Nearby requests (rotating IPs so all reach validation stage)
  for (let i = 0; i < 2500; i++) {
    const ip = `203.0.${(i >> 8) & 255}.${i & 255}`;
    const body = i % 2 === 0
      ? { action: "nearby", center: { latitude: 12.6269, longitude: 80.1927 } } // Mahabalipuram
      : { action: "nearby", center: { latitude: 999, longitude: 80.2 } }; // Invalid coord
    const res = await handlePlacesProxyRequest(
      makePostRequest(JSON.stringify(body), { "cf-connecting-ip": ip }),
      deps,
    );
    assert.equal(res.status, 400);
  }

  // 2,500 unauthorized Details requests (forged tokens)
  for (let i = 0; i < 2500; i++) {
    const ip = `198.51.${(i >> 8) & 255}.${i & 255}`;
    const res = await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "details", placeId: "ChIJArbitraryTarget1", detailsToken: `1800000000.forged${i}` }),
        { "cf-connecting-ip": ip },
      ),
      deps,
    );
    assert.equal(res.status, 403);
  }

  // 2,500 unauthorized Photo requests (forged tokens / arbitrary URLs)
  for (let i = 0; i < 2500; i++) {
    const ip = `192.0.${(i >> 8) & 255}.${i & 255}`;
    const body = i % 3 === 0
      ? { action: "photo", url: "https://evil.example/ssrf" }
      : {
          action: "photo",
          photoName: "places/ChIJArbitraryTarget1/photos/FakePhotoRef0001",
          photoToken: `1800000000.bad${i}`,
        };
    const res = await handlePlacesProxyRequest(
      makePostRequest(JSON.stringify(body), { "cf-connecting-ip": ip }),
      deps,
    );
    assert.ok(res.status === 400 || res.status === 403);
  }

  // Single-IP abusive flood triggers inexpensive burst throttle (429) without touching DB daily quota
  let burst429Count = 0;
  for (let i = 0; i < 150; i++) {
    const res = await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "details", placeId: "ChIJArbitraryTarget1", detailsToken: "1800000000.bad" }),
        { "cf-connecting-ip": "203.0.113.200" },
      ),
      deps,
    );
    if (res.status === 429) burst429Count += 1;
  }
  assert.equal(burst429Count, 50, "101st-150th requests from same IP should hit inexpensive 429 burst guard");

  assert.deepEqual(dailyConsumed, { nearby: 0, details: 0, photo: 0 });
  assert.equal(upstreamCount, 0);

  // Legitimate user still succeeds cleanly with global daily quota intact
  const legitRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { "cf-connecting-ip": "203.0.113.99" },
    ),
    deps,
  );
  assert.equal(legitRes.status, 200);
  assert.equal(dailyConsumed.nearby, 1);
  assert.equal(upstreamCount, 1);
});

test("Q2: Per-client SQL order prevents rate-limited client from incrementing global daily quota under concurrency", async () => {
  // Mirrors 202612180001_harden_rate_limit_order_and_cleanup.sql atomic order:
  // Step 1: check/increment p_bucket_key; RETURN FALSE early if exceeded (NEVER touch p_daily_key!).
  // Step 2: only increment p_daily_key if Step 1 passed.
  const buckets = new Map<string, number>();

  const coordinator = new RateLimiterCoordinator(
    () => ({
      async connect(): Promise<RateLimitClientLike> {
        const txStatements: string[] = [];
        return {
          async queryObject(sql, args = []) {
            const trimmed = sql.trim();
            if (trimmed === "BEGIN" || trimmed === "COMMIT" || trimmed.startsWith("SET LOCAL statement_timeout")) {
              txStatements.push(trimmed);
              return { rows: [] };
            }
            assert.match(sql, /private\.consume_places_rate_limit/);
            assert.ok(
              txStatements.some((s) => s.startsWith("SET LOCAL statement_timeout = '2500'")),
              "SET LOCAL statement_timeout must execute before consume_places_rate_limit",
            );
            const clientBucket = args[0] as string;
            const maxRequests = args[2] as number;
            const dailyBucket = args[3] as string;
            const dailyMax = args[4] as number;

            const clientCount = (buckets.get(clientBucket) ?? 0) + 1;
            buckets.set(clientBucket, Math.min(clientCount, maxRequests + 1));
            if (clientCount > maxRequests) {
              return { rows: [{ allowed: false, remaining: 0, retry_after_seconds: 60, reason: "client_rate_limited" }] };
            }

            const dailyCount = (buckets.get(dailyBucket) ?? 0) + 1;
            buckets.set(dailyBucket, Math.min(dailyCount, dailyMax + 1));
            if (dailyCount > dailyMax) {
              return { rows: [{ allowed: false, remaining: 0, retry_after_seconds: 3600, reason: "daily_quota_exceeded" }] };
            }

            return { rows: [{ allowed: true, remaining: maxRequests - clientCount, retry_after_seconds: 0, reason: "ok" }] };
          },
          release() {},
        };
      },
      async end() {},
    }),
    makeEnv({ RATE_LIMIT_NEARBY_PER_MIN: "5", RATE_LIMIT_DAILY_NEARBY: "100" }),
  );

  const reqA = makePostRequest("{}", { "cf-connecting-ip": "203.0.113.10" });
  const reqB = makePostRequest("{}", { "cf-connecting-ip": "203.0.113.11" });

  // Fire 40 concurrent requests from Client A (limit 5/min)
  const concurrentA = await Promise.all(
    Array.from({ length: 40 }, () => coordinator.checkRateLimit(reqA, "nearby", "user-a")),
  );
  const okA = concurrentA.filter((r) => r.status === "ok").length;
  const limitedA = concurrentA.filter((r) => r.status === "limited").length;
  assert.equal(okA, 5);
  assert.equal(limitedA, 35);
  assert.equal(buckets.get("daily:nearby"), 5, "35 rate-limited requests must NEVER increment daily:nearby");

  // Legitimate Client B is completely unaffected
  const resB = await coordinator.checkRateLimit(reqB, "nearby", "user-b");
  assert.equal(resB.status, "ok");
  assert.equal(buckets.get("daily:nearby"), 6);

  await coordinator.dispose();
});

test("C1: Delayed DB query timeout with @db/postgres PoolClient shape (no client.end) discards poisoned pool and recovers", async () => {
  const createdPools: Array<{ ended: boolean; releaseCalls: number; queryCalls: number }> = [];
  let slowMode = true;

  const coordinator = new RateLimiterCoordinator(
    () => {
      const record = { ended: false, releaseCalls: 0, queryCalls: 0 };
      createdPools.push(record);
      const pool: RateLimitPoolLike = {
        async connect(): Promise<RateLimitClientLike> {
          // Intentionally omits `end()` to mirror real jsr:@db/postgres PoolClient API
          return {
            async queryObject(sql) {
              const trimmed = sql.trim();
              if (trimmed === "BEGIN" || trimmed === "COMMIT" || trimmed.startsWith("SET LOCAL statement_timeout")) {
                return { rows: [] };
              }
              record.queryCalls += 1;
              if (slowMode) {
                return await new Promise((resolve) => {
                  setTimeout(() => resolve({
                    rows: [{ allowed: true, remaining: 10, retry_after_seconds: 0, reason: "ok" }],
                  }), 150);
                });
              }
              return {
                rows: [{ allowed: true, remaining: 19, retry_after_seconds: 0, reason: "ok" }],
              };
            },
            release() {
              record.releaseCalls += 1;
            },
          };
        },
        async end() {
          record.ended = true;
        },
      };
      return pool;
    },
    makeEnv(),
    50,
    40,
  );

  const req = makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }));

  const firstResult = await coordinator.checkRateLimit(req, "nearby", "anon-user-default-uuid");
  assert.equal(firstResult.status, "unavailable");
  assert.equal(createdPools.length, 1);
  assert.equal(createdPools[0].ended, true, "Timed-out pool must be discarded and ended synchronously");
  assert.equal(createdPools[0].releaseCalls, 1, "Client released on discarded pool so pool.end() can settle");

  slowMode = false;
  const secondResult = await coordinator.checkRateLimit(req, "nearby", "anon-user-default-uuid");
  assert.deepEqual(secondResult, { status: "ok", remaining: 19 });
  assert.equal(createdPools.length, 2, "Must allocate a brand-new pool after timeout discard");

  await new Promise((r) => setTimeout(r, 180));
  await coordinator.dispose();
});

test("D1: Cryptographic JWT verification rejects unsigned 3-part strings, static anon JWTs, and verifies real ES256 JWKS", async () => {
  const es256 = await generateES256Fixture("anon-user-es256-real", 1_800_000_000);
  let jwksFetchCount = 0;
  let authUserEndpointCalls = 0;

  const deps = makeDeps({
    env: { SUPABASE_JWT_SECRET: TEST_JWT_SECRET },
    fetchFn: async (input) => {
      if (input.endsWith("/auth/v1/.well-known/jwks.json")) {
        jwksFetchCount += 1;
        return new Response(JSON.stringify(es256.jwksPayload), {
          status: 200,
          headers: { "content-type": "application/json" },
        });
      }
      if (input.endsWith("/auth/v1/user")) {
        authUserEndpointCalls += 1;
        return new Response("{}", { status: 401 });
      }
      if (input.includes("places:searchNearby")) {
        return new Response(JSON.stringify({ places: [] }), {
          status: 200,
          headers: { "content-type": "application/json" },
        });
      }
      throw new Error(`Unexpected URL: ${input}`);
    },
  });

  // 1. Missing apikey & missing Bearer -> 401
  const noAuth = await handlePlacesProxyRequest(
    new Request(`${TEST_SUPABASE_URL}/functions/v1/places-proxy`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ action: "nearby" }),
    }),
    deps,
  );
  assert.equal(noAuth.status, 401);

  // 2. apikey-only (no Bearer) -> 401
  const apikeyOnly = await handlePlacesProxyRequest(
    new Request(`${TEST_SUPABASE_URL}/functions/v1/places-proxy`, {
      method: "POST",
      headers: { "content-type": "application/json", apikey: TEST_PUBLISHABLE_KEY },
      body: JSON.stringify({ action: "nearby" }),
    }),
    deps,
  );
  assert.equal(apikeyOnly.status, 401);

  // 3. sb_publishable_ inside Authorization Bearer -> 401
  const bearerPublishable = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "search", query: "idli" }), {
      authorization: `Bearer ${TEST_PUBLISHABLE_KEY}`,
    }),
    deps,
  );
  assert.equal(bearerPublishable.status, 401);

  // 4. Arbitrary unverified 3-part JWT string (a.b.c) -> MUST BE REJECTED 401
  const fakeThreePart = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby" }), {
      authorization: "Bearer header.payload.signature",
    }),
    deps,
  );
  assert.equal(fakeThreePart.status, 401);

  // 5. Forged valid-looking claims with wrong HS256 secret -> MUST BE REJECTED 401
  const forgedHS256 = await signHS256JWT(
    { sub: "attacker", role: "authenticated", aud: "authenticated", iss: `${TEST_SUPABASE_URL}/auth/v1`, exp: 1_800_000_000 },
    "wrong-signing-secret-that-does-not-match",
  );
  const forgedRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby" }), {
      authorization: `Bearer ${forgedHS256}`,
    }),
    deps,
  );
  assert.equal(forgedRes.status, 401);

  // 6. Real-signed static anon JWT (role: "anon", no sub) -> MUST BE REJECTED 401
  const staticAnonJWT = await signHS256JWT({
    role: "anon",
    aud: "anon",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const staticAnonRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby" }), {
      authorization: `Bearer ${staticAnonJWT}`,
    }),
    deps,
  );
  assert.equal(staticAnonRes.status, 401);

  // 7. Missing or incorrect audience (aud) -> MUST BE REJECTED 401
  const missingAudJWT = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const missingAudRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }), {
      authorization: `Bearer ${missingAudJWT}`,
    }),
    deps,
  );
  assert.equal(missingAudRes.status, 401);

  const wrongAudJWT = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    aud: "other-service",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const wrongAudRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }), {
      authorization: `Bearer ${wrongAudJWT}`,
    }),
    deps,
  );
  assert.equal(wrongAudRes.status, 401);

  // Valid array aud containing "authenticated" -> accepted
  const arrayAudJWT = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    aud: ["authenticated"],
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const arrayAudRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }), {
      authorization: `Bearer ${arrayAudJWT}`,
    }),
    deps,
  );
  assert.equal(arrayAudRes.status, 200);

  // 8. Expired authentic JWT -> MUST BE REJECTED 401
  const expiredJWT = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    aud: "authenticated",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_699_999_999,
  });
  const expiredRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby" }), {
      authorization: `Bearer ${expiredJWT}`,
    }),
    deps,
  );
  assert.equal(expiredRes.status, 401);

  // 9. Real ES256 JWT verified via cached JWKS endpoint -> 200 (zero /auth/v1/user calls, cache reused)
  const validEs256Res1 = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${es256.jwt}` },
    ),
    deps,
  );
  assert.equal(validEs256Res1.status, 200);
  const validEs256Res2 = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${es256.jwt}` },
    ),
    deps,
  );
  assert.equal(validEs256Res2.status, 200);
  assert.equal(jwksFetchCount, 1, "JWKS public keys should be cached within TTL");
  assert.equal(authUserEndpointCalls, 0, "Modern ES256 JWKS auth must not trigger /auth/v1/user calls");

  // 10. Spoofed x-forwarded-for ignored by extractTrustedClientIP
  const reqSpoofXFF = new Request(`${TEST_SUPABASE_URL}/functions/v1/places-proxy`, {
    method: "POST",
    headers: {
      "x-forwarded-for": "1.2.3.4, 5.6.7.8",
      "cf-connecting-ip": "203.0.113.42",
    },
  });
  assert.equal(extractTrustedClientIP(reqSpoofXFF), "203.0.113.42");
});

test("D2: HS256 /auth/v1/user fallback (when SUPABASE_JWT_SECRET unset) requires Auth confirmation and fails closed", async () => {
  let authEndpointMode: "match" | "mismatch_sub" | "unauthorized" | "server_error" | "throw" = "match";
  let authCalls = 0;

  const deps = makeDeps({
    env: { SUPABASE_JWT_SECRET: undefined },
    fetchFn: async (input) => {
      if (input.endsWith("/auth/v1/user")) {
        authCalls += 1;
        if (authEndpointMode === "throw") {
          throw new Error("Auth endpoint unreachable");
        }
        if (authEndpointMode === "unauthorized") {
          return new Response(JSON.stringify({ error: "invalid_jwt" }), { status: 401 });
        }
        if (authEndpointMode === "server_error") {
          return new Response("upstream down", { status: 500 });
        }
        if (authEndpointMode === "mismatch_sub") {
          return new Response(JSON.stringify({ id: "different-real-user-uuid" }), {
            status: 200,
            headers: { "content-type": "application/json" },
          });
        }
        return new Response(JSON.stringify({ id: "anon-user-default-uuid" }), {
          status: 200,
          headers: { "content-type": "application/json" },
        });
      }
      if (input.includes("places:searchNearby")) {
        return new Response(JSON.stringify({ places: [] }), {
          status: 200,
          headers: { "content-type": "application/json" },
        });
      }
      throw new Error(`Unexpected URL: ${input}`);
    },
  });

  // 1. Expired HS256 or bad aud must reject BEFORE hitting /auth/v1/user
  const expiredHS256 = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    aud: "authenticated",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_699_999_999,
  });
  const expiredRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }), {
      authorization: `Bearer ${expiredHS256}`,
    }),
    deps,
  );
  assert.equal(expiredRes.status, 401);

  const wrongAudHS256 = await signHS256JWT({
    sub: "anon-user-default-uuid",
    role: "authenticated",
    aud: "wrong-audience",
    iss: `${TEST_SUPABASE_URL}/auth/v1`,
    exp: 1_800_000_000,
  });
  const wrongAudRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }), {
      authorization: `Bearer ${wrongAudHS256}`,
    }),
    deps,
  );
  assert.equal(wrongAudRes.status, 401);
  assert.equal(authCalls, 0, "Invalid/expired local claims must fail before calling /auth/v1/user");

  // 2. Valid HS256 token succeeds ONLY when Auth confirms matching sub
  authEndpointMode = "match";
  const okRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    deps,
  );
  assert.equal(okRes.status, 200);
  assert.equal(authCalls, 1);

  // 3. Forged/unverified HS256 rejected when Auth returns 401
  authEndpointMode = "unauthorized";
  const badRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    deps,
  );
  assert.equal(badRes.status, 401);

  // 4. Auth endpoint returning mismatched user.id rejects 401 (never trusts unverified JWT sub)
  authEndpointMode = "mismatch_sub";
  const mismatchRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    deps,
  );
  assert.equal(mismatchRes.status, 401);

  // 5. Auth endpoint 500 or network error fails closed (401)
  authEndpointMode = "server_error";
  const err500Res = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    deps,
  );
  assert.equal(err500Res.status, 401);

  authEndpointMode = "throw";
  const throwRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    deps,
  );
  assert.equal(throwRes.status, 401);
});

test("D3: Optional RAAHA_JWT_ISSUER / SUPABASE_JWT_ISSUER supports local Docker issuer split without weakening production checks", async () => {
  const es256 = await generateES256Fixture("anon-local-docker-user", 1_800_000_000, {
    iss: "http://127.0.0.1:54321/auth/v1",
  });
  const otherKeyFixture = await generateES256Fixture("anon-other-key", 1_800_000_000, {
    iss: "http://127.0.0.1:54321/auth/v1",
  });

  const requestedUrls: string[] = [];
  const makeLocalDockerDeps = (envOverrides: Record<string, string | undefined> = {}) =>
    makeDeps({
      env: {
        SUPABASE_URL: "http://kong:8000",
        RAAHA_JWT_ISSUER: "http://127.0.0.1:54321/auth/v1",
        SUPABASE_JWT_SECRET: undefined,
        ...envOverrides,
      },
      fetchFn: async (input) => {
        requestedUrls.push(input);
        if (input === "http://kong:8000/auth/v1/.well-known/jwks.json") {
          return new Response(JSON.stringify(es256.jwksPayload), {
            status: 200,
            headers: { "content-type": "application/json" },
          });
        }
        if (input === `${TEST_SUPABASE_URL}/auth/v1/.well-known/jwks.json`) {
          return new Response(JSON.stringify(es256.jwksPayload), {
            status: 200,
            headers: { "content-type": "application/json" },
          });
        }
        if (input.includes("places:searchNearby")) {
          return new Response(JSON.stringify({ places: [] }), {
            status: 200,
            headers: { "content-type": "application/json" },
          });
        }
        throw new Error(`Unexpected fetch URL: ${input}`);
      },
    });

  // 1. Explicit RAAHA_JWT_ISSUER and fallback SUPABASE_JWT_ISSUER both accept local GoTrue JWT while JWKS uses internal SUPABASE_URL
  const localDeps = makeLocalDockerDeps();
  const validLocalRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${es256.jwt}` },
    ),
    localDeps,
  );
  assert.equal(validLocalRes.status, 200);
  assert.equal(requestedUrls.includes("http://kong:8000/auth/v1/.well-known/jwks.json"), true);

  const supabasePrefixedOverrideRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${es256.jwt}` },
    ),
    makeLocalDockerDeps({
      RAAHA_JWT_ISSUER: undefined,
      SUPABASE_JWT_ISSUER: "http://127.0.0.1:54321/auth/v1",
    }),
  );
  assert.equal(supabasePrefixedOverrideRes.status, 200);

  // 2. Incorrect or missing issuer is rejected even with valid signature when SUPABASE_JWT_ISSUER is set
  for (const badIss of ["http://kong:8000/auth/v1", "https://attacker.example/auth/v1", undefined]) {
    const claims: Record<string, unknown> = badIss === undefined ? {} : { iss: badIss };
    const jwtWithBadIss = badIss === undefined
      ? (() => {
          // Sign payload without iss
          return es256.signClaims({ iss: "" });
        })()
      : es256.signClaims(claims);
    const badIssRes = await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
        { authorization: `Bearer ${await jwtWithBadIss}` },
      ),
      makeLocalDockerDeps(),
    );
    assert.equal(badIssRes.status, 401);
  }

  // 3. Missing overrides preserve strict production derivation from SUPABASE_URL
  const prodDeps = makeLocalDockerDeps({
    SUPABASE_URL: TEST_SUPABASE_URL,
    RAAHA_JWT_ISSUER: undefined,
    SUPABASE_JWT_ISSUER: undefined,
  });
  const prodToken = await es256.signClaims({ iss: `${TEST_SUPABASE_URL}/auth/v1` });
  const prodAccepted = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${prodToken}` },
    ),
    prodDeps,
  );
  assert.equal(prodAccepted.status, 200);

  const localIssuerRejectedInProd = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${es256.jwt}` },
    ),
    prodDeps,
  );
  assert.equal(localIssuerRejectedInProd.status, 401);

  // 4. With matching SUPABASE_JWT_ISSUER, signature, audience, expiry, role, and sub stay enforced
  const badSigRes = await handlePlacesProxyRequest(
    makePostRequest(
      JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
      { authorization: `Bearer ${otherKeyFixture.jwt}` },
    ),
    makeLocalDockerDeps(),
  );
  assert.equal(badSigRes.status, 401);

  const badAudJwt = await es256.signClaims({ aud: "wrong-aud" });
  assert.equal(
    (await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
        { authorization: `Bearer ${badAudJwt}` },
      ),
      makeLocalDockerDeps(),
    )).status,
    401,
  );

  const expiredJwt = await es256.signClaims({ exp: 1_699_999_999 });
  assert.equal(
    (await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
        { authorization: `Bearer ${expiredJwt}` },
      ),
      makeLocalDockerDeps(),
    )).status,
    401,
  );

  const nonAuthRoleJwt = await es256.signClaims({ role: "anon" });
  assert.equal(
    (await handlePlacesProxyRequest(
      makePostRequest(
        JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } }),
        { authorization: `Bearer ${nonAuthRoleJwt}` },
      ),
      makeLocalDockerDeps(),
    )).status,
    401,
  );
});

test("E1: Chennai boundaries, invalid coords, B3 deferral, rate limiting, and sanitized errors", async () => {
  let upstreamCalled = false;
  const deps = makeDeps({
    fetchFn: async () => {
      upstreamCalled = true;
      return new Response("{}", { status: 200 });
    },
  });

  // 1. Mahabalipuram rejected cleanly -> 400 outside_service_area, 0 upstream fetches
  const maha = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 12.6269, longitude: 80.1927 } })),
    deps,
  );
  assert.equal(maha.status, 400);
  assert.equal((await maha.json()).error.code, "outside_service_area");

  // 2. Missing / out-of-range coords -> 400 bad_request
  const badCoord = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 95.0, longitude: 80.2 } })),
    deps,
  );
  assert.equal(badCoord.status, 400);

  // 3. Within 100m inside southern E1-S6 polygon edge -> empty places, 0 upstream fetches
  const edge = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 12.76235, longitude: 80.23300 } })),
    deps,
  );
  assert.equal(edge.status, 200);
  assert.deepEqual((await edge.json()).places, []);

  // 4. B3 search and autocomplete remain disabled (501)
  const searchRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "search", query: "coffee" })),
    deps,
  );
  assert.equal(searchRes.status, 501);

  assert.equal(upstreamCalled, false);

  // 5. Rate limited -> 429 + Retry-After
  const limitedDeps = makeDeps({
    checkRateLimit: async () => ({ status: "limited", retryAfterSeconds: 42, reason: "client_rate_limited" }),
  });
  const limitedRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    limitedDeps,
  );
  assert.equal(limitedRes.status, 429);
  assert.equal(limitedRes.headers.get("retry-after"), "42");

  // 6. Rate limiter unavailable -> 503 with zero secret/DB URL leakage
  const unavailDeps = makeDeps({
    checkRateLimit: async () => ({ status: "unavailable" }),
  });
  const unavailRes = await handlePlacesProxyRequest(
    makePostRequest(JSON.stringify({ action: "nearby", center: { latitude: 13.0418, longitude: 80.2341 } })),
    unavailDeps,
  );
  assert.equal(unavailRes.status, 503);
  const rawText = await unavailRes.text();
  assert.doesNotMatch(rawText, /postgres:|test-google-key|test-rate-limit-salt|test-supabase-hs256/);
});

test("Service area: 39-vertex Swift parity, 1e-9 boundary inclusion, and updated exclusions", () => {
  // 1. Exact vertex-by-vertex parity against Raaha/Features/Explore/ChennaiServiceArea.swift
  const swiftPath = path.resolve(
    path.dirname(new URL(import.meta.url).pathname),
    "../../../Raaha/Features/Explore/ChennaiServiceArea.swift",
  );
  const swiftSource = fs.readFileSync(swiftPath, "utf8");
  const blockMatch = swiftSource.match(/chennaiBoundaryPolygon:\s*\[CLLocationCoordinate2D\]\s*=\s*\[([\s\S]*?)\]/);
  assert.ok(blockMatch, "Expected chennaiBoundaryPolygon in ChennaiServiceArea.swift");
  const swiftVertices = Array.from(
    blockMatch[1].matchAll(/CLLocationCoordinate2D\(latitude:\s*([0-9.-]+),\s*longitude:\s*([0-9.-]+)\)/g),
  ).map((m) => ({ latitude: Number(m[1]), longitude: Number(m[2]) }));

  assert.equal(CHENNAI_BOUNDARY_POLYGON.length, 39);
  assert.equal(swiftVertices.length, 39);
  for (let i = 0; i < 39; i++) {
    assert.equal(CHENNAI_BOUNDARY_POLYGON[i].latitude, swiftVertices[i].latitude);
    assert.equal(CHENNAI_BOUNDARY_POLYGON[i].longitude, swiftVertices[i].longitude);
  }

  assert.deepEqual(CHENNAI_BOUNDING_BOX, {
    minLat: 12.65200,
    maxLat: 13.23360,
    minLon: 79.90500,
    maxLon: 80.33450,
  });

  // 2. Boundary-inclusive checks across all 39 vertices & 195 edge points
  for (const vertex of CHENNAI_BOUNDARY_POLYGON) {
    assert.equal(containsCoordinateInChennaiPolygon(vertex), true);
  }

  const fractions = [0.25, 0.3, 0.5, 0.7, 1 / 3];
  let edgePoints = 0;
  for (let i = 0; i < CHENNAI_BOUNDARY_POLYGON.length; i++) {
    const a = CHENNAI_BOUNDARY_POLYGON[i];
    const b = CHENNAI_BOUNDARY_POLYGON[(i + 1) % CHENNAI_BOUNDARY_POLYGON.length];
    for (const t of fractions) {
      assert.equal(
        containsCoordinateInChennaiPolygon({
          latitude: a.latitude + (b.latitude - a.latitude) * t,
          longitude: a.longitude + (b.longitude - a.longitude) * t,
        }),
        true,
      );
      edgePoints++;
    }

    const mid = { latitude: (a.latitude + b.latitude) / 2, longitude: (a.longitude + b.longitude) / 2 };
    const dLat = b.latitude - a.latitude;
    const dLon = b.longitude - a.longitude;
    const len = Math.hypot(dLat, dLon);
    const nx = -dLon / len;
    const ny = dLat / len;
    const sign = containsCoordinateInChennaiPolygon({
      latitude: mid.latitude + 1e-5 * nx,
      longitude: mid.longitude + 1e-5 * ny,
    }) ? 1 : -1;

    assert.equal(
      containsCoordinateInChennaiPolygon({
        latitude: mid.latitude + sign * 1e-11 * nx,
        longitude: mid.longitude + sign * 1e-11 * ny,
      }),
      true,
    );
    assert.equal(
      containsCoordinateInChennaiPolygon({
        latitude: mid.latitude - sign * 2e-9 * nx,
        longitude: mid.longitude - sign * 2e-9 * ny,
      }),
      false,
    );
  }
  assert.equal(edgePoints, 195);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: Number.NaN, longitude: 80.2 }), false);

  // Bounding-box extrema padding checks (±1e-9° around E17, S1, W2)
  const maxLatVertex = { latitude: 13.23360, longitude: 80.33450 }; // E17
  const minLatVertex = { latitude: 12.65200, longitude: 79.99000 }; // S1
  const minLonVertex = { latitude: 12.90000, longitude: 79.90500 }; // W2
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: maxLatVertex.latitude + 5e-10, longitude: maxLatVertex.longitude }), true);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: minLatVertex.latitude - 5e-10, longitude: minLatVertex.longitude }), true);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: minLonVertex.latitude, longitude: minLonVertex.longitude - 5e-10 }), true);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: maxLatVertex.latitude + 2e-9, longitude: maxLatVertex.longitude }), false);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: minLatVertex.latitude - 2e-9, longitude: minLatVertex.longitude }), false);
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: minLonVertex.latitude, longitude: minLonVertex.longitude - 2e-9 }), false);
  // Diagonal outside E17 still fails segment tolerance even inside padded BBox (hypot ≈ 1.131e-9° > 1e-9°)
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: maxLatVertex.latitude + 8e-10, longitude: maxLatVertex.longitude + 8e-10 }), false);

  // 3. Required hubs inside & outside
  const requiredInside = [
    { latitude: 12.96661, longitude: 79.94581 }, // Sriperumbudur
    { latitude: 12.82344, longitude: 80.04504 }, // SRM IST, Kattankulathur
    { latitude: 12.81833, longitude: 80.03842 }, // Potheri
    { latitude: 12.84395, longitude: 80.06068 }, // Guduvancheri
    { latitude: 12.79582, longitude: 80.02691 }, // Maraimalai Nagar
    { latitude: 12.76120, longitude: 80.00407 }, // Singaperumal Koil
    { latitude: 12.68409, longitude: 79.98364 }, // Chengalpattu
    { latitude: 12.92453, longitude: 80.11505 }, // Tambaram
    { latitude: 12.90525, longitude: 80.08833 }, // Perungalathur
    { latitude: 12.89215, longitude: 80.08296 }, // Vandalur
  ];
  for (const pt of requiredInside) {
    assert.equal(containsCoordinateInChennaiPolygon(pt), true);
    const safeRadius = computeSafeNearbyRadiusMeters(pt);
    assert.notEqual(safeRadius, null);
    assert.ok((safeRadius ?? 0) >= 100);
  }

  // Direct < 100 m unit check + 360-point perimeter containment verification
  assert.equal(computeSafeNearbyRadiusMeters({ latitude: 12.76235, longitude: 80.23300 }), null);

  const perimeterTestAnchors = [
    { latitude: 12.96661, longitude: 79.94581 }, // Sriperumbudur (~3.32 km clearance)
    { latitude: 12.68409, longitude: 79.98364 }, // Chengalpattu (~2.97 km clearance)
    { latitude: 13.05000, longitude: 80.28240 }, // Marina Beach (~486 m clearance)
  ];
  const EARTH_RADIUS_METERS = 6_371_008.8;
  for (const anchor of perimeterTestAnchors) {
    const safeRadius = computeSafeNearbyRadiusMeters(anchor);
    assert.notEqual(safeRadius, null);
    const radius = safeRadius!;
    assert.ok(radius >= 100 && radius <= 5000);
    const angularDist = radius / EARTH_RADIUS_METERS;
    const lat1 = (anchor.latitude * Math.PI) / 180;
    const lon1 = (anchor.longitude * Math.PI) / 180;
    for (let deg = 0; deg < 360; deg++) {
      const bearing = (deg * Math.PI) / 180;
      const sinLat2 = Math.sin(lat1) * Math.cos(angularDist) + Math.cos(lat1) * Math.sin(angularDist) * Math.cos(bearing);
      const lat2 = Math.asin(Math.min(1, Math.max(-1, sinLat2)));
      const lon2 = lon1 + Math.atan2(
        Math.sin(bearing) * Math.sin(angularDist) * Math.cos(lat1),
        Math.cos(angularDist) - Math.sin(lat1) * Math.sin(lat2),
      );
      const perimeterPoint = { latitude: (lat2 * 180) / Math.PI, longitude: (lon2 * 180) / Math.PI };
      assert.equal(containsCoordinateInChennaiPolygon(perimeterPoint), true);
      assert.ok(haversineMeters(anchor, perimeterPoint) <= radius + 1e-6);
    }
  }
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: 12.61960, longitude: 80.19365 }), false); // Mahabalipuram
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: 12.72586, longitude: 80.18952 }), false); // Thiruporur
  assert.equal(containsCoordinateInChennaiPolygon({ latitude: 12.60212, longitude: 80.05915 }), false); // Thirukazhukundram

  // 4. Updated administrative exclusions (Sriperumbudur/Oragadam preserved despite Kanchipuram District; Kanchipuram locality & Thirukazhukundram excluded)
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [
        { types: ["country"], shortText: "IN", longText: "India" },
        { types: ["administrative_area_level_1"], longText: "Tamil Nadu" },
        { types: ["administrative_area_level_2"], longText: "Kanchipuram" },
        { types: ["locality"], longText: "Sriperumbudur" },
      ],
      "NH48, Sriperumbudur, Kanchipuram District, Tamil Nadu 602105",
    ),
    false,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [
        { types: ["administrative_area_level_2"], longText: "Kancheepuram" },
        { types: ["locality"], longText: "Oragadam" },
      ],
      "SH48, Oragadam, Kanchipuram, Tamil Nadu 602105",
    ),
    false,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Kanchipuram" }],
      "Gandhi Rd, Kanchipuram, Tamil Nadu",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Kancheepuram" }],
      "Gandhi Rd, Kancheepuram, Tamil Nadu",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Thirukazhukundram" }],
      "Thirukazhukundram, Tamil Nadu",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      undefined,
      "Near Main Rd, Thirukazhukundram, Tamil Nadu",
    ),
    true,
  );
  // Missing/undefined addressComponents with Kanchipuram District in formattedAddress preserves Sriperumbudur
  assert.equal(
    isExcludedByAdministrativeMetadata(
      undefined,
      "NH48, Sriperumbudur, Kanchipuram District, Tamil Nadu",
    ),
    false,
  );
  // Explicit Mamallapuram & Thiruporur exclusions (both structured & formattedAddress)
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Mamallapuram" }],
      "East Raja St, Mamallapuram, Tamil Nadu",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      undefined,
      "Shore Temple Rd, Mamallapuram, Tamil Nadu 603104",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Thiruporur" }],
      "OMR, Thiruporur, Tamil Nadu",
    ),
    true,
  );
  assert.equal(
    isExcludedByAdministrativeMetadata(
      undefined,
      "OMR Main Rd, Thiruporur, Tamil Nadu 603110",
    ),
    true,
  );
  // Existing Mahabalipuram exclusion preserved
  assert.equal(
    isExcludedByAdministrativeMetadata(
      [{ types: ["locality"], longText: "Mahabalipuram" }],
      "Mahabalipuram, Tamil Nadu",
    ),
    true,
  );
});
