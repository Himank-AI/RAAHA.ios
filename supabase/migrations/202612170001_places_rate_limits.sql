-- Hardened shared atomic rate limiter for Supabase `places-proxy` Edge Function.
-- Both the rate-limit table and the atomic RPC reside strictly inside the
-- unexposed `private` schema (never exposed to PostgREST or public/anon/authenticated).

CREATE SCHEMA IF NOT EXISTS private;

REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO service_role;

CREATE TABLE IF NOT EXISTS private.places_rate_limits (
    bucket_key TEXT PRIMARY KEY,
    window_start TIMESTAMPTZ NOT NULL,
    request_count INT NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE private.places_rate_limits ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE private.places_rate_limits FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE private.places_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION private.consume_places_rate_limit(
    p_bucket_key TEXT,
    p_window_seconds INT,
    p_max_requests INT,
    p_daily_key TEXT,
    p_daily_max INT
)
RETURNS TABLE (
    allowed BOOLEAN,
    remaining INT,
    retry_after_seconds INT,
    reason TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, pg_temp
AS $$
DECLARE
    v_now TIMESTAMPTZ := clock_timestamp();
    v_window_cutoff TIMESTAMPTZ := v_now - make_interval(secs => GREATEST(p_window_seconds, 1));
    v_daily_cutoff TIMESTAMPTZ := v_now - INTERVAL '24 hours';
    v_client_count INT;
    v_client_start TIMESTAMPTZ;
    v_daily_count INT;
    v_daily_start TIMESTAMPTZ;
    v_retry INT;
BEGIN
    -- Abort any stalled rate-limit statement server-side before the 3,000 ms Edge timeout.
    PERFORM set_config('statement_timeout', '2500', true);

    IF p_bucket_key IS NULL OR length(trim(p_bucket_key)) = 0 OR p_daily_key IS NULL OR length(trim(p_daily_key)) = 0 THEN
        RETURN QUERY SELECT FALSE, 0, GREATEST(p_window_seconds, 1), 'invalid_bucket'::TEXT;
        RETURN;
    END IF;

    -- 1. Atomic check/increment on global daily circuit-breaker bucket
    INSERT INTO private.places_rate_limits (bucket_key, window_start, request_count, updated_at)
    VALUES (p_daily_key, v_now, 1, v_now)
    ON CONFLICT (bucket_key) DO UPDATE
    SET
        window_start = CASE
            WHEN private.places_rate_limits.window_start <= v_daily_cutoff THEN v_now
            ELSE private.places_rate_limits.window_start
        END,
        request_count = CASE
            WHEN private.places_rate_limits.window_start <= v_daily_cutoff THEN 1
            ELSE LEAST(private.places_rate_limits.request_count + 1, p_daily_max + 1)
        END,
        updated_at = v_now
    RETURNING private.places_rate_limits.request_count, private.places_rate_limits.window_start
    INTO v_daily_count, v_daily_start;

    IF v_daily_count > GREATEST(p_daily_max, 0) THEN
        v_retry := GREATEST(1, CEIL(EXTRACT(EPOCH FROM ((v_daily_start + INTERVAL '24 hours') - v_now)))::INT);
        RETURN QUERY SELECT FALSE, 0, v_retry, 'daily_quota_exceeded'::TEXT;
        RETURN;
    END IF;

    -- 2. Atomic check/increment on per-client window bucket
    INSERT INTO private.places_rate_limits (bucket_key, window_start, request_count, updated_at)
    VALUES (p_bucket_key, v_now, 1, v_now)
    ON CONFLICT (bucket_key) DO UPDATE
    SET
        window_start = CASE
            WHEN private.places_rate_limits.window_start <= v_window_cutoff THEN v_now
            ELSE private.places_rate_limits.window_start
        END,
        request_count = CASE
            WHEN private.places_rate_limits.window_start <= v_window_cutoff THEN 1
            ELSE LEAST(private.places_rate_limits.request_count + 1, p_max_requests + 1)
        END,
        updated_at = v_now
    RETURNING private.places_rate_limits.request_count, private.places_rate_limits.window_start
    INTO v_client_count, v_client_start;

    IF v_client_count > GREATEST(p_max_requests, 0) THEN
        v_retry := GREATEST(
            1,
            CEIL(EXTRACT(EPOCH FROM ((v_client_start + make_interval(secs => GREATEST(p_window_seconds, 1))) - v_now)))::INT
        );
        RETURN QUERY SELECT FALSE, 0, v_retry, 'client_rate_limited'::TEXT;
        RETURN;
    END IF;

    RETURN QUERY SELECT
        TRUE,
        GREATEST(0, p_max_requests - v_client_count),
        0,
        'ok'::TEXT;
END;
$$;

REVOKE ALL ON FUNCTION private.consume_places_rate_limit(TEXT, INT, INT, TEXT, INT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.consume_places_rate_limit(TEXT, INT, INT, TEXT, INT) TO service_role;
