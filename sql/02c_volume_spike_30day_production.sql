-- =============================================================================
-- 02c_volume_spike_30day_production.sql | Production Variant (Not Run on 48h Data)
-- =============================================================================
-- W2 D3: 30-Day Daily Baseline Production Query (PRD Section 10.4)
-- NOTE: Cannot be executed on the 48-hour Kaggle source; requires a production
--       table `payments.transactions` with `txn_ts` (TIMESTAMP) and `merchant_id`.
-- =============================================================================

WITH daily AS (
    SELECT
        merchant_id,
        DATE_TRUNC('day', txn_ts)::date AS txn_date,
        COUNT(*)                        AS txn_count
    FROM payments.transactions
    WHERE txn_ts >= CURRENT_DATE - INTERVAL '45 days'
    GROUP BY merchant_id, DATE_TRUNC('day', txn_ts)::date
),
baseline AS (
    SELECT
        d.*,
        AVG(txn_count) OVER (
            PARTITION BY merchant_id
            ORDER BY txn_date
            RANGE BETWEEN INTERVAL '30 days' PRECEDING
                      AND INTERVAL '1 day' PRECEDING
        ) AS avg_30d,
        COUNT(*) OVER (
            PARTITION BY merchant_id
            ORDER BY txn_date
            RANGE BETWEEN INTERVAL '30 days' PRECEDING
                      AND INTERVAL '1 day' PRECEDING
        ) AS active_days_30d
    FROM daily d
)
SELECT
    merchant_id,
    txn_date,
    txn_count,
    ROUND(avg_30d, 1)                                      AS avg_30d,
    ROUND((txn_count - avg_30d) / NULLIF(avg_30d, 0) * 100, 1) AS pct_over_baseline
FROM baseline
WHERE active_days_30d >= 14
  AND txn_count >= 4 * avg_30d   -- +300% over 30-day average
  AND txn_date = CURRENT_DATE - 1
ORDER BY pct_over_baseline DESC;
