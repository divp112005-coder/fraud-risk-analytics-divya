-- =============================================================================
-- 01_load_data.sql | Load Week 1 CSVs into fraud_risk_db & Reconcile
-- =============================================================================
-- Run from repository root using psql:
--   psql -U postgres -d fraud_risk_db -f sql/01_load_data.sql
--
-- Prerequisites:
--   1. Database `fraud_risk_db` exists.
--   2. Schema has been created via `sql/00_schema.sql`.
-- =============================================================================

\set ON_ERROR_STOP on

\echo '>>> Truncating target tables for idempotent reload...'
TRUNCATE TABLE transactions_scored, segment_profile, threshold_curve;

\echo '>>> Loading segment_profile.csv (20 rows)...'
\copy segment_profile (risk_segment, txn_count, fraud_count, total_amount, avg_amount, fraud_loss, avg_fraud_probability, fraud_rate, risk_lift, risk_tier) FROM 'data/processed/segment_profile.csv' WITH (FORMAT csv, HEADER true);

\echo '>>> Loading threshold_curve.csv (101 rows)...'
\copy threshold_curve (threshold, flagged, tp, fp, fn, tn, precision, recall, fpr, prevented_loss, missed_loss) FROM 'data/processed/threshold_curve.csv' WITH (FORMAT csv, HEADER true);

\echo '>>> Loading transactions_scored.csv (283,726 rows)...'
\copy transactions_scored (txn_id, time_seconds, day_index, hour_index, hour_of_day, amount, risk_segment, is_fraud, fraud_probability, risk_score) FROM 'data/processed/transactions_scored.csv' WITH (FORMAT csv, HEADER true);

\echo '>>> Updating PostgreSQL planner statistics (ANALYZE)...'
ANALYZE segment_profile;
ANALYZE threshold_curve;
ANALYZE transactions_scored;

\echo '>>> Table row counts:'
SELECT 'segment_profile'     AS table_name, COUNT(*) AS row_count FROM segment_profile
UNION ALL
SELECT 'threshold_curve'     AS table_name, COUNT(*) AS row_count FROM threshold_curve
UNION ALL
SELECT 'transactions_scored' AS table_name, COUNT(*) AS row_count FROM transactions_scored;

\echo '>>> Golden Reconciliation Check (Expected: 283,726 | 473 | $58,591.39):'
SELECT
    COUNT(*)                                                              AS total_transactions,
    SUM(is_fraud)                                                         AS fraud_cases,
    ROUND(SUM(is_fraud)::numeric / COUNT(*) * 100, 4)                     AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2)          AS total_fraud_loss,
    CASE
        WHEN COUNT(*) = 283726
         AND SUM(is_fraud) = 473
         AND ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) = 58591.39
        THEN 'PASS - Matches Week 1 Golden Numbers'
        ELSE 'FAIL - Mismatch detected!'
    END                                                                   AS reconciliation_status
FROM transactions_scored;
