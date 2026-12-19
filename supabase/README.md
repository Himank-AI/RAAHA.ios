# RAAHA Local Backend Development (Official Supabase Docker Stack)

RAAHA's Google Places backend runs locally using **Supabase's official Docker environment** (`supabase start` + `supabase functions serve`). No custom `Dockerfile` or `docker-compose.yml` is required—the Supabase CLI orchestrates local PostgreSQL 17, GoTrue Auth, Kong Gateway (`verify_jwt = true`), and the Deno Edge Runtime (`places-proxy`) automatically.

---

## 1. Prerequisites

1. **Docker Engine:** Install [Docker Desktop](https://www.docker.com/products/docker-desktop/) or [OrbStack](https://orbstack.dev/) and ensure the Docker daemon is running.
2. **Supabase CLI** (`brew install supabase/tap/supabase`).
3. **Optional Host Test Tools** (for running unit/type checks outside containers):
   - **Node.js 24+** (`node --test supabase/functions/places-proxy/placesProxy.test.ts`)
   - **Deno 2+** (`deno check supabase/functions/places-proxy/index.ts`)

---

## 2. Production Isolation Rules

- **Never** pass `--remote` or `--linked` during local development.
- **Never** run `supabase db push`, `supabase functions deploy`, `supabase config push`, or `supabase secrets set` unless intentionally performing an authorized remote deployment.
- All local commands (`supabase start`, `supabase stop`, `supabase status`, `supabase db reset`, `supabase functions serve`) operate exclusively against local Docker containers on `127.0.0.1` (`54321` API Gateway, `54322` PostgreSQL).
- Keep real secrets out of Git: use gitignored `supabase/.env.local` for Edge env vars and gitignored `Config/Secrets.xcconfig` for iOS client URL/publishable key configuration.

---

## 3. Initial Local Setup

1. Create your local gitignored Edge Function env file from the template:
   ```zsh
   cp supabase/.env.example supabase/.env.local
   ```
2. Generate random local secrets for `RATE_LIMIT_SALT` and `PLACE_TOKEN_SECRET`:
   ```zsh
   openssl rand -hex 32   # paste into RATE_LIMIT_SALT
   openssl rand -hex 32   # paste into PLACE_TOKEN_SECRET
   ```
   Leave `GOOGLE_PLACES_API_KEY` as a dummy placeholder (`local-dummy-key`) if you do not have an active Google Cloud billing key.

   > **Why `RAAHA_JWT_ISSUER` is set in `supabase/.env.local`:** Inside Docker, `supabase functions serve` injects `SUPABASE_URL=http://kong:8000` so the Edge container reaches GoTrue/JWKS over the internal Docker network, while local GoTrue mints client session JWTs with `iss=http://127.0.0.1:54321/auth/v1`. Setting `RAAHA_JWT_ISSUER=http://127.0.0.1:54321/auth/v1` (named with `RAAHA_` because Supabase CLI skips custom `SUPABASE_*` keys in `--env-file`) aligns local issuer verification without weakening security; keep `RAAHA_JWT_ISSUER` **unset** in production secrets so hosted deployments strictly derive issuer from `SUPABASE_URL`.

---

## 4. Start, Serve, Reset & Stop Commands

```zsh
# 1. Start the official local Supabase Docker stack & apply migrations in supabase/migrations/
supabase start

# 2. Inspect local endpoints & auto-generated local dev keys (URL, publishable/anon key, DB URL)
supabase status -o env

# 3. Serve the `places-proxy` Edge Function locally (preserves verify_jwt = true from config.toml)
supabase functions serve places-proxy --env-file supabase/.env.local

# 4. Reset local Postgres cleanly from migrations (does NOT touch remote Supabase)
supabase db reset

# 5. Stop local Docker containers cleanly
supabase stop
```

---

## 5. Testing Locally Without Google Cloud Billing

Even with a dummy `GOOGLE_PLACES_API_KEY` (zero GCP billing), you can verify Auth, JWT validation, request limits, Chennai boundary enforcement, Postgres rate limiting, and full mock-upstream proxy flows:

### A. Automated Backend Tests & Type Check (No Docker or Google Billing Required)
```zsh
node --test supabase/functions/places-proxy/placesProxy.test.ts
deno check supabase/functions/places-proxy/index.ts
```
Covers end-to-end `nearby` → `detailsToken` → `details` → `photoToken` → Google CDN photo streaming, capability-token binding/expiry, 4 KB body limits, ES256/HS256 JWT validation, per-client-first Postgres quota ordering, and the 39-vertex Chennai polygon.

### B. Live Local Docker Stack Smoke Checks (With Dummy `GOOGLE_PLACES_API_KEY`)
Read `API_URL` and `ANON_KEY` (or `PUBLISHABLE_KEY`) from `supabase status -o env`, then run:

1. **Create an anonymous local session (verifies `config.toml` `[auth] enable_anonymous_sign_ins = true`):**
   ```zsh
   curl -s -X POST "http://127.0.0.1:54321/auth/v1/signup" \
     -H "Content-Type: application/json" \
     -H "apikey: <LOCAL_ANON_OR_PUBLISHABLE_KEY>" \
     -d '{}'
   ```
2. **Verify `verify_jwt = true` + `security.ts` rejects missing/invalid JWTs (`401`):**
   ```zsh
   curl -i -X POST "http://127.0.0.1:54321/functions/v1/places-proxy" \
     -H "Content-Type: application/json" \
     -H "apikey: <LOCAL_ANON_OR_PUBLISHABLE_KEY>" \
     -d '{"action":"nearby","center":{"latitude":13.0418,"longitude":80.2341}}'
   ```
3. **Verify B3 deferred search (`501 deferred_policy_clearance`):**
   ```zsh
   curl -i -X POST "http://127.0.0.1:54321/functions/v1/places-proxy" \
     -H "Content-Type: application/json" \
     -H "apikey: <LOCAL_ANON_OR_PUBLISHABLE_KEY>" \
     -H "Authorization: Bearer <LOCAL_ACCESS_TOKEN>" \
     -d '{"action":"search","query":"coffee"}'
   ```
4. **Verify Chennai polygon boundary rejection (`400 outside_service_area`) & `< 100 m` edge skip (`200 []`):**
   ```zsh
   curl -i -X POST "http://127.0.0.1:54321/functions/v1/places-proxy" \
     -H "Content-Type: application/json" \
     -H "apikey: <LOCAL_ANON_OR_PUBLISHABLE_KEY>" \
     -H "Authorization: Bearer <LOCAL_ACCESS_TOKEN>" \
     -d '{"action":"nearby","center":{"latitude":12.9716,"longitude":77.5946}}'
   ```
5. **Verify `403` capability token enforcement & live Postgres rate limiter (`429`):**
   - Sending `{"action":"details","placeId":"ChIJ_0123456789"}` without a valid `detailsToken` returns `403 unauthorized_place_id`.
   - Sending valid T. Nagar `nearby` requests exercises `private.consume_places_rate_limit` in local Postgres (`429 rate_limited` after `RATE_LIMIT_NEARBY_PER_MIN` requests; before throttling, the dummy key causes Google upstream to fail cleanly with `502 upstream_error`).

### C. iOS Simulator Testing
- For offline UI, GPX (`SRM_Kattankulathur.gpx`), and location cache-bypass testing, launch RAAHA with **`-RAAHAUseMockPlaces`** (`#if DEBUG` only).
- To test `SupabaseAnonymousAuthService` against local Docker Auth (`http://127.0.0.1:54321`), temporarily point gitignored `Config/Secrets.xcconfig` at local `supabase status` values and launch **without** `-RAAHAUseMockPlaces`.

---

## 6. Checks Requiring Real Google Cloud Credentials

The following cannot be verified against Google servers using a dummy key and require an authorized project key restricted to **Places API (New)**:
- Live upstream responses from `places.googleapis.com/v1/places:searchNearby` (Pro fields).
- Live Place Details hydration (`places/{id}`) and `detailsToken` minting from real Google Place IDs.
- Live Place Photos resolution (`places/{id}/photos/{photoId}/media`) and CDN byte streaming (`*.googleusercontent.com` / `*.ggpht.com`).
