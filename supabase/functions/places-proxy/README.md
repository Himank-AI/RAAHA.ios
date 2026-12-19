# `places-proxy` Supabase Edge Function

Proxies RAAHA Phase 3 Google Places API (New v1) **Nearby Discovery**, **Place Details**, and **Photo Streaming** without exposing Google API credentials in the iOS client.

> **Local Docker Setup:** See [supabase/README.md](../../README.md) and [supabase/.env.example](../../.env.example) for running the official local Supabase Docker stack (`supabase start` + `supabase functions serve`) without connecting to production.

> **B3 Policy Status:** `places:searchText` (`action: "search"`) and `places:autocomplete` (`action: "autocomplete"`) remain intentionally disabled (`HTTP 501 deferred_policy_clearance`) pending written Google Maps Platform licensing/policy clearance regarding Chennai 17-vertex polygon enforcement.

## Security Controls Implemented

- **Supabase Anonymous Sign-Ins & Gateway `verify_jwt = true` (`supabase/config.toml`, `security.ts`):**
  - iOS obtains a real anonymous Supabase Auth session (`POST /auth/v1/signup`, persisted in Keychain and refreshed via `/auth/v1/token?grant_type=refresh_token`), sending both `apikey: <sb_publishable_or_anon_key>` and `Authorization: Bearer <session-jwt>`.
  - Gateway `[functions.places-proxy] verify_jwt = true` enforces gateway JWT validation, and `validateClientAuth` inside `security.ts` independently requires `role === "authenticated"`, a non-empty `sub` claim, valid expiry/issuer, and cryptographic signature verification (`ES256`/`RS256` JWKS, `HS256` `SUPABASE_JWT_SECRET`, or `/auth/v1/user` verification). Unverified three-part strings and static `anon`/`apikey`-only callers are always rejected (`401`).
- **Validation Before Global Daily Quota (`handler.ts`, `202612180001_harden_rate_limit_order_and_cleanup.sql`):**
  - Requests pass `ClientBurstLimiter` (isolate-level anti-flood), 4 KB streaming body limits (`security.ts`), coordinate/polygon validation, regex checks, and client-bound capability verification **before** invoking `private.consume_places_rate_limit`.
  - Inside `private.consume_places_rate_limit`, the per-client window bucket is checked and incremented **first**; over-limit clients return `client_rate_limited` (`429`) immediately without touching the shared `daily:<action>` counter.
- **User-Bound Capability Tokens (`security.ts`, `handler.ts`):**
  - `nearby` mints a 15-minute HMAC-SHA256 `detailsToken` bound to `v2:details:{placeId}:{sha256(sub)}:{exp}`.
  - `details` mints a 15-minute HMAC-SHA256 `photoToken` bound to `v2:photo:{photoName}:{sha256(sub)}:{exp}`.
  - Cross-client replay (`sub` mismatch), tampering, resource substitution, and expiration fail `403`.
  - *Multi-use within 15-minute TTL rationale:* Stateless user-bound tokens allow legitimate retries and detail-view photo loads without a third DB write/lock per request; abuse is bounded by per-client limits (`30/min`), user binding, 5 MB photo caps, and the global daily circuit breaker.
- **Rate-Limiter DB Timeout & Pool Lifecycle (`rateLimiterCore.ts`, `202612170001` + `202612180001`):**
  - Server-side `statement_timeout = 2500` inside `private.consume_places_rate_limit` aborts stalled SQL queries cleanly.
  - Timed-out/errored pools are discarded synchronously (`discardPool`) before cleanup. Note that `jsr:@db/postgres@^0.19` `PoolClient` exposes `.release()` rather than `.end()`, so unsafe clients are released only after detaching and ending the pool.
  - `private.cleanup_expired_places_rate_limits()` prunes stale expired rows on maintenance runs (service-role only).

## Required Pre-Deployment Steps

1. **Enable Anonymous Sign-Ins in Supabase Dashboard** (`Authentication -> Providers -> Anonymous Sign-Ins`).
2. **Apply migrations sequentially:** `supabase db push` (`202612170001_places_rate_limits.sql`, `202612180001_harden_rate_limit_order_and_cleanup.sql`).
3. **Restrict Google Cloud API Key** solely to **Places API (New)** with quotas and billing alerts (`50%`, `80%`, `100%`).
4. **Configure Supabase Secrets (never commit to Git):**
   ```zsh
   supabase secrets set \
     GOOGLE_PLACES_API_KEY="YOUR_GOOGLE_PLACES_KEY" \
     RATE_LIMIT_SALT="$(openssl rand -hex 32)" \
     PLACE_TOKEN_SECRET="$(openssl rand -hex 32)" \
     RAAHA_ALLOWED_CLIENT_KEYS="YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY"
   ```
   *(Supabase automatically injects `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_DB_URL` into hosted Edge Functions.)*
5. **Local Edge Logic Tests (Node 24+):**
   ```zsh
   node --test supabase/functions/places-proxy/placesProxy.test.ts
   ```
6. **Deno / Live PostgreSQL Verification (when Deno + local Postgres are installed):**
   - `deno check supabase/functions/places-proxy/index.ts`
   - Apply both migrations to a local PostgreSQL test DB and exercise `jsr:@db/postgres@^0.19` `Pool` under a simulated slow lock/`pg_sleep` timeout before production deployment.
7. **Deploy Edge Function (`verify_jwt = true` from `supabase/config.toml`):**
   ```zsh
   supabase functions deploy places-proxy
   ```
