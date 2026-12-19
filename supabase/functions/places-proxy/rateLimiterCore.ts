import { sha256Hex } from "./security.ts";

export type ProxyAction = "nearby" | "details" | "photo";

export interface RateLimitQueryRow {
  allowed: boolean;
  remaining: number;
  retry_after_seconds: number;
  reason: string;
}

export interface RateLimitClientLike {
  queryObject<T = RateLimitQueryRow>(
    sql: string,
    args?: unknown[],
  ): Promise<{ rows: T[] }>;
  release(): void;
  /**
   * `@db/postgres` `PoolClient` does not expose `.end()` (it only provides `.release()`).
   * Optional here so both real `@db/postgres` clients and direct-termination doubles work safely.
   */
  end?: () => Promise<void>;
}

export interface RateLimitPoolLike {
  connect(): Promise<RateLimitClientLike>;
  end(): Promise<void>;
}

export type PoolFactory = (dbUrl: string) => RateLimitPoolLike;

export type RateLimitCheckOutcome =
  | { status: "ok"; remaining: number }
  | { status: "limited"; retryAfterSeconds: number; reason: string }
  | { status: "unavailable" };

export interface QuotaConfig {
  perMinute: number;
  perDay: number;
}

export const POOL_SIZE = 2;
export const DEFAULT_DB_CONNECT_TIMEOUT_MS = 3000;
export const DEFAULT_DB_QUERY_TIMEOUT_MS = 3000;
export const DEFAULT_PG_STATEMENT_TIMEOUT_MS = 2500;
const MAX_QUOTA_CAP = 1_000_000;

export function parsePositiveInt(raw: string | undefined, fallback: number): number {
  if (!raw) return fallback;
  const parsed = Number.parseInt(raw, 10);
  if (!Number.isFinite(parsed) || parsed <= 0) return fallback;
  return Math.min(parsed, MAX_QUOTA_CAP);
}

export function quotaForAction(
  action: ProxyAction,
  getEnv: (name: string) => string | undefined,
): QuotaConfig {
  switch (action) {
    case "nearby":
      return {
        perMinute: parsePositiveInt(getEnv("RATE_LIMIT_NEARBY_PER_MIN"), 20),
        perDay: parsePositiveInt(getEnv("RATE_LIMIT_DAILY_NEARBY"), 5000),
      };
    case "details":
      return {
        perMinute: parsePositiveInt(getEnv("RATE_LIMIT_DETAILS_PER_MIN"), 30),
        perDay: parsePositiveInt(getEnv("RATE_LIMIT_DAILY_DETAILS"), 5000),
      };
    case "photo":
      return {
        perMinute: parsePositiveInt(getEnv("RATE_LIMIT_PHOTO_PER_MIN"), 30),
        perDay: parsePositiveInt(getEnv("RATE_LIMIT_DAILY_PHOTO"), 5000),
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
export function extractTrustedClientIP(req: Request): string {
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

async function runWithTimeout<T>(
  work: (isTimedOut: () => boolean) => Promise<T>,
  timeoutMs: number,
  timeoutCode: "connect_timeout" | "query_timeout",
  onLateResolve?: (value: T) => void,
): Promise<T> {
  let timedOut = false;
  let timer: ReturnType<typeof setTimeout> | undefined;

  const trackedWork = work(() => timedOut).then(
    (value) => {
      if (timedOut && onLateResolve) {
        try {
          onLateResolve(value);
        } catch {
          // Swallow late-cleanup errors.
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

export class RateLimiterCoordinator {
  private sharedPool: RateLimitPoolLike | null = null;
  private sharedPoolUrl: string | null = null;
  private readonly createPool: PoolFactory;
  private readonly getEnv: (name: string) => string | undefined;
  private readonly connectTimeoutMs: number;
  private readonly queryTimeoutMs: number;

  constructor(
    createPool: PoolFactory,
    getEnv: (name: string) => string | undefined,
    connectTimeoutMs = DEFAULT_DB_CONNECT_TIMEOUT_MS,
    queryTimeoutMs = DEFAULT_DB_QUERY_TIMEOUT_MS,
  ) {
    this.createPool = createPool;
    this.getEnv = getEnv;
    this.connectTimeoutMs = connectTimeoutMs;
    this.queryTimeoutMs = queryTimeoutMs;
  }

  private getOrCreatePool(dbUrl: string): RateLimitPoolLike {
    if (this.sharedPool && this.sharedPoolUrl === dbUrl) {
      return this.sharedPool;
    }
    if (this.sharedPool) {
      const stale = this.sharedPool;
      this.sharedPool = null;
      this.sharedPoolUrl = null;
      void stale.end().catch(() => {});
    }
    this.sharedPool = this.createPool(dbUrl);
    this.sharedPoolUrl = dbUrl;
    return this.sharedPool;
  }

  private discardPool(targetPool: RateLimitPoolLike): void {
    if (this.sharedPool === targetPool) {
      this.sharedPool = null;
      this.sharedPoolUrl = null;
    }
    void targetPool.end().catch(() => {});
  }

  async dispose(): Promise<void> {
    if (this.sharedPool) {
      const current = this.sharedPool;
      this.sharedPool = null;
      this.sharedPoolUrl = null;
      await current.end().catch(() => {});
    }
  }

  async checkRateLimit(req: Request, action: ProxyAction, userSub?: string): Promise<RateLimitCheckOutcome> {
    const dbUrl = this.getEnv("SUPABASE_DB_URL")?.trim();
    const salt = this.getEnv("RATE_LIMIT_SALT")?.trim();

    if (!dbUrl || !salt) {
      logRateLimiterUnavailable(action, "missing_config");
      return { status: "unavailable" };
    }

    const clientIP = extractTrustedClientIP(req);
    const normalizedSub = userSub?.trim() ?? "";
    const identityMaterial = clientIP !== "unverified"
      ? `${salt}:ip:${clientIP}`
      : normalizedSub
      ? `${salt}:sub:${normalizedSub}`
      : `${salt}:ip:unverified`;
    const clientHash = await sha256Hex(identityMaterial);
    const quota = quotaForAction(action, this.getEnv);

    const clientBucket = `client:${action}:${clientHash}`;
    const dailyBucket = `daily:${action}`;

    const pool = this.getOrCreatePool(dbUrl);
    let client: RateLimitClientLike | null = null;
    let clientUnsafe = false;

    try {
      const activeClient = await runWithTimeout(
        () => pool.connect(),
        this.connectTimeoutMs,
        "connect_timeout",
        (lateClient) => {
          this.discardPool(pool);
          if (lateClient.end) {
            void lateClient.end().catch(() => {});
          } else {
            try {
              lateClient.release();
            } catch {
              // Ignore release errors on discarded pool.
            }
          }
        },
      );
      client = activeClient;

      // Apply statement_timeout in a transaction *before* invoking the RPC so PostgreSQL
      // arms its server-side timer prior to starting the top-level SELECT statement.
      const result = await runWithTimeout(
        async (isTimedOut) => {
          await activeClient.queryObject("BEGIN");
          if (isTimedOut()) throw new Error("query_timeout");
          await activeClient.queryObject(`SET LOCAL statement_timeout = '${DEFAULT_PG_STATEMENT_TIMEOUT_MS}'`);
          if (isTimedOut()) throw new Error("query_timeout");
          const queryResult = await activeClient.queryObject<RateLimitQueryRow>(
            `SELECT allowed, remaining, retry_after_seconds, reason
             FROM private.consume_places_rate_limit($1, $2, $3, $4, $5)`,
            [clientBucket, 60, quota.perMinute, dailyBucket, quota.perDay],
          );
          if (isTimedOut()) throw new Error("query_timeout");
          await activeClient.queryObject("COMMIT");
          return queryResult;
        },
        this.queryTimeoutMs,
        "query_timeout",
      );

      const first = result.rows[0];
      if (!first || typeof first.allowed !== "boolean") {
        clientUnsafe = true;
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
      clientUnsafe = true;
      // Discard the pool synchronously BEFORE cleanup so no subsequent caller
      // can acquire this pool or its timed-out client.
      this.discardPool(pool);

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
        if (clientUnsafe) {
          // Discard the pool first so the client is never returned to a live shared pool;
          // terminate directly if supported, or release to allow `pool.end()` teardown to settle.
          this.discardPool(pool);
          if (client.end) {
            void client.end().catch(() => {});
          } else {
            try {
              client.release();
            } catch {
              // Ignore release errors during unsafe connection teardown.
            }
          }
        } else {
          try {
            client.release();
          } catch {
            this.discardPool(pool);
          }
        }
      }
    }
  }
}
