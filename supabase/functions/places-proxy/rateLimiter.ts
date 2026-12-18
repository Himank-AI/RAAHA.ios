import { Pool } from "jsr:@db/postgres@^0.19";

export type ProxyAction = "nearby" | "details" | "photo";

export interface RateLimitResult {
  allowed: boolean;
  remaining: number;
  retryAfterSeconds: number;
  reason: string;
}

interface QuotaConfig {
  perMinute: number;
  perDay: number;
}

const POOL_SIZE = 2;
const DB_CONNECT_TIMEOUT_MS = 3000;
const DB_QUERY_TIMEOUT_MS = 3000;
const MAX_QUOTA_CAP = 1_000_000;

let sharedPool: Pool | null = null;
let sharedPoolUrl: string | null = null;

function getPool(dbUrl: string): Pool {
  if (sharedPool && sharedPoolUrl === dbUrl) {
    return sharedPool;
  }
  if (sharedPool) {
    const stalePool = sharedPool;
    sharedPool = null;
    sharedPoolUrl = null;
    void stalePool.end().catch(() => {});
  }
  sharedPool = new Pool(dbUrl, POOL_SIZE, true);
  sharedPoolUrl = dbUrl;
  return sharedPool;
}

function resetPool(targetPool: Pool): void {
  if (sharedPool === targetPool) {
    sharedPool = null;
    sharedPoolUrl = null;
  }
  void targetPool.end().catch(() => {});
}

async function runWithTimeout<T>(
  work: Promise<T>,
  timeoutMs: number,
  timeoutCode: "connect_timeout" | "query_timeout",
  onLateResolve?: (value: T) => void,
): Promise<T> {
  let timedOut = false;
  let timer: number | undefined;

  // Attach late-settlement handlers so timed-out Promises never cause unhandled
  // rejections or leak checked-out database clients after timeout.
  const trackedWork = work.then(
    (value) => {
      if (timedOut && onLateResolve) {
        try {
          onLateResolve(value);
        } catch {
          // Swallow cleanup errors from late-settling connections.
        }
      }
      return value;
    },
    (err) => {
      if (timedOut) {
        return undefined as unknown as T;
      }
      throw err;
    },
  );

  try {
    return await Promise.race([
      trackedWork,
      new Promise<never>((_, reject) => {
        timer = setTimeout(() => {
          timedOut = true;
          reject(new Error(timeoutCode));
        }, timeoutMs);
      }),
    ]);
  } finally {
    if (timer !== undefined) {
      clearTimeout(timer);
    }
  }
}

function parsePositiveInt(raw: string | undefined, fallback: number): number {
  if (!raw) return fallback;
  const parsed = Number.parseInt(raw, 10);
  if (!Number.isFinite(parsed) || parsed <= 0) return fallback;
  return Math.min(parsed, MAX_QUOTA_CAP);
}

export function quotaForAction(action: ProxyAction): QuotaConfig {
  switch (action) {
    case "nearby":
      return {
        perMinute: parsePositiveInt(Deno.env.get("RATE_LIMIT_NEARBY_PER_MIN"), 20),
        perDay: parsePositiveInt(Deno.env.get("RATE_LIMIT_DAILY_NEARBY"), 5000),
      };
    case "details":
      return {
        perMinute: parsePositiveInt(Deno.env.get("RATE_LIMIT_DETAILS_PER_MIN"), 30),
        perDay: parsePositiveInt(Deno.env.get("RATE_LIMIT_DAILY_DETAILS"), 5000),
      };
    case "photo":
      return {
        perMinute: parsePositiveInt(Deno.env.get("RATE_LIMIT_PHOTO_PER_MIN"), 30),
        perDay: parsePositiveInt(Deno.env.get("RATE_LIMIT_DAILY_PHOTO"), 5000),
      };
  }
}

function isValidIPv4OrIPv6(value: string): boolean {
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > 45) return false;
  return /^[0-9a-fA-F:.]+$/.test(trimmed);
}

/**
 * Extracts client IP strictly from platform-verified edge proxy headers
 * (`cf-connecting-ip`, `x-real-ip`), ignoring spoofable leftmost XFF chains.
 */
function extractTrustedClientIP(req: Request): string {
  const cfIP = req.headers.get("cf-connecting-ip");
  if (cfIP && isValidIPv4OrIPv6(cfIP)) {
    return cfIP.trim();
  }

  const realIP = req.headers.get("x-real-ip");
  if (realIP && isValidIPv4OrIPv6(realIP)) {
    return realIP.trim();
  }

  return "unverified";
}

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function logRateLimiterUnavailable(
  action: ProxyAction,
  reason: "missing_config" | "connect_timeout" | "query_timeout" | "invalid_row" | "db_error",
): void {
  // Emit only fixed non-sensitive codes; never log DB URIs, SQL, IPs, or raw driver messages.
  console.warn(JSON.stringify({
    action,
    rateLimiter: "unavailable",
    reason,
  }));
}

/**
 * Enforces atomic per-client and global daily rate limits via `private.consume_places_rate_limit`
 * over `SUPABASE_DB_URL`, keeping `private` unexposed to PostgREST.
 * Fails closed (`status: "unavailable"`) whenever configuration or Postgres is unreachable.
 */
export async function checkRateLimit(
  req: Request,
  action: ProxyAction,
): Promise<
  | { status: "ok"; remaining: number }
  | { status: "limited"; retryAfterSeconds: number; reason: string }
  | { status: "unavailable" }
> {
  const dbUrl = Deno.env.get("SUPABASE_DB_URL")?.trim();
  const salt = Deno.env.get("RATE_LIMIT_SALT")?.trim();

  if (!dbUrl || !salt) {
    logRateLimiterUnavailable(action, "missing_config");
    return { status: "unavailable" };
  }

  const clientIP = extractTrustedClientIP(req);
  const clientHash = await sha256Hex(`${salt}:${clientIP}`);
  const quota = quotaForAction(action);

  const clientBucket = `client:${action}:${clientHash}`;
  const dailyBucket = `daily:${action}`;

  const pool = getPool(dbUrl);
  let client: Awaited<ReturnType<Pool["connect"]>> | null = null;
  let shouldResetPool = false;

  try {
    client = await runWithTimeout(
      pool.connect(),
      DB_CONNECT_TIMEOUT_MS,
      "connect_timeout",
      (lateClient) => {
        lateClient.release();
        resetPool(pool);
      },
    );

    const result = await runWithTimeout(
      client.queryObject<{
        allowed: boolean;
        remaining: number;
        retry_after_seconds: number;
        reason: string;
      }>(
        `SELECT allowed, remaining, retry_after_seconds, reason
         FROM private.consume_places_rate_limit($1, $2, $3, $4, $5)`,
        [clientBucket, 60, quota.perMinute, dailyBucket, quota.perDay],
      ),
      DB_QUERY_TIMEOUT_MS,
      "query_timeout",
    );

    const first = result.rows[0];
    if (!first || typeof first.allowed !== "boolean") {
      logRateLimiterUnavailable(action, "invalid_row");
      return { status: "unavailable" };
    }

    if (!first.allowed) {
      return {
        status: "limited",
        retryAfterSeconds: Math.max(1, first.retry_after_seconds ?? 60),
        reason: first.reason ?? "rate_limited",
      };
    }

    return {
      status: "ok",
      remaining: Math.max(0, first.remaining ?? 0),
    };
  } catch (err) {
    shouldResetPool = true;
    const message = err instanceof Error ? err.message : "";
    if (message === "connect_timeout") {
      logRateLimiterUnavailable(action, "connect_timeout");
    } else if (message === "query_timeout") {
      logRateLimiterUnavailable(action, "query_timeout");
    } else {
      logRateLimiterUnavailable(action, "db_error");
    }
    return { status: "unavailable" };
  } finally {
    if (client) {
      try {
        client.release();
      } catch {
        shouldResetPool = true;
      }
    }
    if (shouldResetPool) {
      resetPool(pool);
    }
  }
}
