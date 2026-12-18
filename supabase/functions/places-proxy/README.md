# `places-proxy` Supabase Edge Function

Proxies RAAHA Phase 3 Google Places API (New v1) **Nearby Discovery**, **Place Details**, and **Photo Streaming** without exposing Google API credentials in the iOS client.

> **B3 Policy Status:** `places:searchText` (`action: "search"`) and `places:autocomplete` (`action: "autocomplete"`) are intentionally disabled (`HTTP 501 deferred_policy_clearance`) pending written Google Maps Platform licensing/policy clearance regarding Chennai 17-vertex polygon enforcement.

## Required Pre-Deployment Steps

Do **not** deploy or expose this function without completing all steps below:

1. **Apply the private-schema atomic Postgres rate-limit migration:**
   ```zsh
   supabase db push
   # Applies supabase/migrations/202612170001_places_rate_limits.sql
   # Creates private.places_rate_limits & private.consume_places_rate_limit(...)
   # Revokes PUBLIC/anon/authenticated access; invokes via SUPABASE_DB_URL so `private` stays hidden from PostgREST.
   ```
2. **Restrict Google Cloud API Key:**
   - In Google Cloud Console, restrict the key solely to **Places API (New)**.
   - Set per-minute and daily quota limits and configure billing budget alerts (`50%`, `80%`, `100%`).
3. **Configure Supabase Secrets (never commit to Git):**
   ```zsh
   supabase secrets set \
     GOOGLE_PLACES_API_KEY="YOUR_GOOGLE_PLACES_KEY" \
     RATE_LIMIT_SALT="$(openssl rand -hex 32)"
   ```
   *(Supabase automatically injects `SUPABASE_DB_URL` into hosted Edge Functions using SSL and direct/session connectivity; keep default session mode (`5432`) or Supavisor statement-tracking compatibility when using `jsr:@db/postgres`.)*
4. **Optional Quota Overrides (Edge Function env vars):**
   - `RATE_LIMIT_NEARBY_PER_MIN` (default `20`), `RATE_LIMIT_DAILY_NEARBY` (default `5000`)
   - `RATE_LIMIT_DETAILS_PER_MIN` (default `30`), `RATE_LIMIT_DAILY_DETAILS` (default `5000`)
   - `RATE_LIMIT_PHOTO_PER_MIN` (default `30`), `RATE_LIMIT_DAILY_PHOTO` (default `5000`)
5. **Deploy Edge Function:**
   ```zsh
   supabase functions deploy places-proxy
   ```
