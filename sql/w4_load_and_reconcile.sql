-- =============================================================================
-- w4_load_and_reconcile.sql | PostgreSQL 15+ Week 4 Load & Reconciliation
-- =============================================================================
-- Loads Week 1 processed CSVs into `transactions_scored`, `segment_profile`,
-- and `threshold_curve`, updates planner statistics, creates/refreshes BI
-- helper views (`vw_fraud_txn_bi`, `vw_volume_spikes`), and runs FILTER-based
-- golden reconciliation checks.
--
-- Run from repository root:
--   psql -U postgres -d fraud_risk_db -f sql/w4_load_and_reconcile.sql
--
-- Golden Reconciliation Targets:
--   * Total transactions : 283,726
--   * Fraud cases        : 473 (0.1667%)
--   * Total fraud loss   : 58,591.39
-- =============================================================================

\set ON_ERROR_STOP on

\echo '>>> 1. Truncating tables for clean Week 4 reload...'
TRUNCATE TABLE transactions_scored, segment_profile, threshold_curve;

\echo '>>> 2. Loading Week 1 CSVs via client-side \copy...'
\copy segment_profile (risk_segment, txn_count, fraud_count, total_amount, avg_amount, fraud_loss, avg_fraud_probability, fraud_rate, risk_lift, risk_tier) FROM 'data/processed/segment_profile.csv' WITH (FORMAT csv, HEADER true);
\copy threshold_curve (threshold, flagged, tp, fp, fn, tn, precision, recall, fpr, prevented_loss, missed_loss) FROM 'data/processed/threshold_curve.csv' WITH (FORMAT csv, HEADER true);
\copy transactions_scored (txn_id, time_seconds, day_index, hour_index, hour_of_day, amount, risk_segment, is_fraud, fraud_probability, risk_score) FROM 'data/processed/transactions_scored.csv' WITH (FORMAT csv, HEADER true);

\echo '>>> 3. Refreshing PostgreSQL planner statistics (ANALYZE)...'
ANALYZE segment_profile;
ANALYZE threshold_curve;
ANALYZE transactions_scored;

\echo '>>> 4. Creating/refreshing Power BI helper views...'
CREATE OR REPLACE VIEW vw_fraud_txn_bi AS
SELECT
    t.txn_id,
    t.time_seconds,
    t.day_index,
    t.hour_index,
    t.hour_of_day,
    t.amount,
    t.risk_segment,
    t.is_fraud,
    t.fraud_probability,
    t.risk_score,
    s.risk_tier,
    s.fraud_rate AS segment_fraud_rate
FROM transactions_scored t
JOIN segment_profile s USING (risk_segment);

CREATE OR REPLACE VIEW vw_volume_spikes AS
WITH params AS (
    SELECT 4.0 AS spike_multiplier, 12 AS min_history_hours, 20 AS min_volume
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
        COUNT(t.txn_id)             AS txn_count,
        COALESCE(SUM(t.is_fraud), 0) AS fraud_count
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
            PARTITION BY risk_segment ORDER BY hour_index
            ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING
        ) AS baseline_avg,
        COUNT(*) OVER (
            PARTITION BY risk_segment ORDER BY hour_index
            ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING
        ) AS history_hours,
        LAG(txn_count, 24) OVER (
            PARTITION BY risk_segment ORDER BY hour_index
        ) AS same_hour_prev_day
    FROM hourly_volume hv
),
scored AS (
    SELECT
        b.*,
        ROUND(b.txn_count / NULLIF(b.baseline_avg, 0), 2) AS spike_ratio,
        ROUND((b.txn_count - b.baseline_avg) / NULLIF(b.baseline_avg, 0) * 100, 1) AS pct_change
    FROM baseline b
)
SELECT
    s.risk_segment,
    s.hour_index,
    s.hour_index % 24        AS hour_of_day,
    s.txn_count,
    ROUND(s.baseline_avg, 1) AS baseline_avg,
    s.spike_ratio,
    s.pct_change,
    s.same_hour_prev_day,
    s.fraud_count,
    sp.risk_tier
FROM scored s
CROSS JOIN params p
LEFT JOIN segment_profile sp ON sp.risk_segment = s.risk_segment
WHERE s.history_hours >= p.min_history_hours
  AND s.txn_count     >= p.min_volume
  AND s.spike_ratio   >= p.spike_multiplier;

\echo '>>> 5. Golden Reconciliation Checks (using FILTER)...'
SELECT
    COUNT(*)                                                                  AS total_rows,
    COUNT(*) FILTER (WHERE is_fraud = 1)                                      AS fraud_cases,
    COUNT(*) FILTER (WHERE is_fraud = 0)                                      AS legitimate_cases,
    ROUND(COUNT(*) FILTER (WHERE is_fraud = 1)::numeric / COUNT(*) * 100, 4)  AS fraud_rate_pct,
    ROUND(COALESCE(SUM(amount) FILTER (WHERE is_fraud = 1), 0), 2)            AS total_fraud_loss,
    CASE
        WHEN COUNT(*) = 283726
         AND COUNT(*) FILTER (WHERE is_fraud = 1) = 473
         AND ROUND(COALESCE(SUM(amount) FILTER (WHERE is_fraud = 1), 0), 2) = 58591.39
        THEN 'PASS'
        ELSE 'FAIL'
    END                                                                       AS txn_reconciliation
FROM transactions_scored;

SELECT
    COUNT(*)                                     AS segment_rows,
    SUM(txn_count)                               AS segment_txn_sum,
    SUM(fraud_count)                             AS segment_fraud_sum,
    ROUND(SUM(fraud_loss), 2)                    AS segment_loss_sum,
    CASE
        WHEN COUNT(*) = 20
         AND SUM(txn_count) = 283726
         AND SUM(fraud_count) = 473
         AND ROUND(SUM(fraud_loss), 2) = 58591.39
        THEN 'PASS'
        ELSE 'FAIL'
    END                                          AS segment_reconciliation
FROM segment_profile;

SELECT
    COUNT(*)                                     AS threshold_rows,
    MIN(threshold)                               AS min_threshold,
    MAX(threshold)                               AS max_threshold
FROM threshold_curve;
