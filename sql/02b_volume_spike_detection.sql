-- =============================================================================
-- 02b_volume_spike_detection.sql | PostgreSQL 16 (fraud_risk_db)
-- =============================================================================
-- W2 D3: Volume Spike Detection (300% Above Trailing 24-Hour Baseline)
--   * Builds a dense grid of every risk_segment x every hour (0..47) using
--     generate_series(0, 47) so zero-transaction hours count as 0.
--   * Computes 24-hour trailing baseline (ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING)
--     excluding the current hour.
--   * Flags hours where txn_count >= 4.0 * baseline_avg (+300%), with
--     min_history_hours >= 12 and min_volume >= 20.
--   * Compares against same_hour_prev_day via LAG(txn_count, 24).
-- =============================================================================

WITH params AS (
    SELECT
        4.0 AS spike_multiplier,   -- 4x baseline = +300%
        24  AS baseline_hours,     -- trailing window length
        12  AS min_history_hours,  -- need at least this much history
        20  AS min_volume          -- ignore tiny absolute volumes
),
grid AS (
    SELECT s.risk_segment, h.hour_index
    FROM (SELECT DISTINCT risk_segment FROM transactions_scored) s
    CROSS JOIN generate_series(0, 47) AS h(hour_index)
),
hourly_volume AS (
    SELECT
        g.risk_segment,
        g.hour_index,
        COUNT(t.txn_id)                                    AS txn_count,
        COALESCE(SUM(t.is_fraud), 0)                       AS fraud_count,
        COALESCE(SUM(t.amount), 0)                         AS txn_amount
    FROM grid g
    LEFT JOIN transactions_scored t
        ON t.risk_segment = g.risk_segment
       AND t.hour_index   = g.hour_index
    GROUP BY g.risk_segment, g.hour_index
),
baseline AS (
    SELECT
        hv.*,
        AVG(txn_count) OVER (
            PARTITION BY risk_segment
            ORDER BY hour_index
            ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING
        ) AS baseline_avg,
        COUNT(*) OVER (
            PARTITION BY risk_segment
            ORDER BY hour_index
            ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING
        ) AS history_hours,
        LAG(txn_count, 24) OVER (
            PARTITION BY risk_segment
            ORDER BY hour_index
        ) AS same_hour_prev_day
    FROM hourly_volume hv
),
scored AS (
    SELECT
        b.*,
        ROUND(b.txn_count / NULLIF(b.baseline_avg, 0), 2)                        AS spike_ratio,
        ROUND((b.txn_count - b.baseline_avg) / NULLIF(b.baseline_avg, 0) * 100, 1) AS pct_change
    FROM baseline b
)
SELECT
    s.risk_segment,
    s.hour_index,
    s.hour_index % 24                                      AS hour_of_day,
    s.txn_count,
    ROUND(s.baseline_avg, 1)                               AS baseline_avg,
    s.spike_ratio,
    s.pct_change,
    s.same_hour_prev_day,
    s.fraud_count,
    sp.risk_tier,
    CASE
        WHEN s.same_hour_prev_day IS NOT NULL
         AND s.txn_count >= p.spike_multiplier * s.same_hour_prev_day
        THEN 'Spike vs baseline AND vs same hour yesterday'
        ELSE 'Spike vs baseline only'
    END                                                    AS spike_type
FROM scored s
CROSS JOIN params p
LEFT JOIN segment_profile sp ON sp.risk_segment = s.risk_segment
WHERE s.history_hours >= p.min_history_hours
  AND s.txn_count     >= p.min_volume
  AND s.spike_ratio   >= p.spike_multiplier
ORDER BY s.spike_ratio DESC, s.txn_count DESC;
