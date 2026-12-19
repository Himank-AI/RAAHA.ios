-- Corrective migration fixing global daily quota exhaustion & adding expired row pruning.
-- Preserves `202612170001_places_rate_limits.sql` migration history without rewriting it.
--
-- Key fixes:
-- 1. Enforces per-client throttling BEFORE incrementing the shared global daily bucket so
--    rate-limited/abusive clients can never exhaust `daily:*` for legitimate users.
-- 2. Adds an index on `window_start` for bounded expired-row maintenance.
-- 3. Adds a non-destructive service-role cleanup helper for expired `client:*` / `daily:*` rows.

CREATE INDEX IF NOT EXISTS idx_places_rate_limits_window_start
    ON private.places_rate_limits (window_start);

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
    v_window_seconds INT := GREATEST(COALESCE(p_window_seconds, 60), 1);
    v_max_requests INT := GREATEST(COALESCE(p_max_requests, 0), 0);
    v_daily_max INT := GREATEST(COALESCE(p_daily_max, 0), 0);
    v_window_cutoff TIMESTAMPTZ := v_now - make_interval(secs => v_window_seconds);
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
        RETURN QUERY SELECT FALSE, 0, v_window_seconds, 'invalid_bucket'::TEXT;
        RETURN;
    END IF;

    -- 1. Atomic check/increment on per-client window bucket FIRST.
    --    If this caller is already over their per-client allowance, return immediately
    --    WITHOUT touching or incrementing the shared global daily quota (`p_daily_key`).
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
            ELSE LEAST(private.places_rate_limits.request_count + 1, v_max_requests + 1)
        END,
        updated_at = v_now
    RETURNING private.places_rate_limits.request_count, private.places_rate_limits.window_start
    INTO v_client_count, v_client_start;

    IF v_client_count > v_max_requests THEN
        v_retry := GREATEST(
            1,
            CEIL(EXTRACT(EPOCH FROM ((v_client_start + make_interval(secs => v_window_seconds)) - v_now)))::INT
        );
        RETURN QUERY SELECT FALSE, 0, v_retry, 'client_rate_limited'::TEXT;
        RETURN;
    END IF;

    -- 2. Atomic check/increment on global daily circuit-breaker bucket SECOND.
    --    Only reached by validated requests that passed per-client throttling.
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
            ELSE LEAST(private.places_rate_limits.request_count + 1, v_daily_max + 1)
        END,
        updated_at = v_now
    RETURNING private.places_rate_limits.request_count, private.places_rate_limits.window_start
    INTO v_daily_count, v_daily_start;

    IF v_daily_count > v_daily_max THEN
        v_retry := GREATEST(1, CEIL(EXTRACT(EPOCH FROM ((v_daily_start + INTERVAL '24 hours') - v_now)))::INT);
        RETURN QUERY SELECT FALSE, 0, v_retry, 'daily_quota_exceeded'::TEXT;
        RETURN;
    END IF;

    RETURN QUERY SELECT
        TRUE,
        GREATEST(0, v_max_requests - v_client_count),
        0,
        'ok'::TEXT;
END;
$$;

CREATE OR REPLACE FUNCTION private.cleanup_expired_places_rate_limits(
    p_client_max_age INTERVAL DEFAULT INTERVAL '2 hours',
    p_daily_max_age INTERVAL DEFAULT INTERVAL '48 hours'
)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = private, pg_temp
AS $$
DECLARE
    v_now TIMESTAMPTZ := clock_timestamp();
    v_deleted INT := 0;
BEGIN
    PERFORM set_config('statement_timeout', '2500', true);

    DELETE FROM private.places_rate_limits
    WHERE
        (bucket_key LIKE 'client:%' AND window_start <= v_now - GREATEST(COALESCE(p_client_max_age, INTERVAL '2 hours'), INTERVAL '1 minute'))
        OR (bucket_key LIKE 'daily:%' AND window_start <= v_now - GREATEST(COALESCE(p_daily_max_age, INTERVAL '48 hours'), INTERVAL '24 hours'));

    GET DIAGNOSTICS v_deleted = ROW_COUNT;
    RETURN v_deleted;
END;
$$;

REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO service_role;

REVOKE ALL ON TABLE private.places_rate_limits FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE private.places_rate_limits TO service_role;

REVOKE ALL ON FUNCTION private.consume_places_rate_limit(TEXT, INT, INT, TEXT, INT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.consume_places_rate_limit(TEXT, INT, INT, TEXT, INT) TO service_role;

REVOKE ALL ON FUNCTION private.cleanup_expired_places_rate_limits(INTERVAL, INTERVAL) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.cleanup_expired_places_rate_limits(INTERVAL, INTERVAL) TO service_role;
