-- =============================================================================
-- 02_segment_and_time_analytics.sql | PostgreSQL 16 (fraud_risk_db)
-- =============================================================================
-- Covers Week 2 analytical queries on `transactions_scored` & `segment_profile`:
--   1. Behavioural Risk Segment (BRS-01..BRS-20) performance, lift & loss concentration
--   2. 3-Hour Rolling Fraud Rate by Segment (RANGE window) + Peak Window per Segment
--   3. Hourly (hour_of_day) Peak Fraud Z-Test (95% & Bonferroni) + Day-Index Split
--   4. Transaction Amount Band Analysis (Zero, Micro, Low, Medium, High, Very High)
--
-- Golden Reconciliation Baseline (every full-population breakdown sums to):
--   * Total transactions : 283,726
--   * Fraud cases        : 473
--   * Total fraud loss   : $58,591.39
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Behavioural Risk Segment (BRS-01..BRS-20): Performance, Lift & Concentration
-- -----------------------------------------------------------------------------
\echo '>>> 1A. Segment Performance, Risk Lift & Cumulative Loss Concentration'
WITH overall AS (
    SELECT
        COUNT(*)                                           AS total_txns,
        SUM(is_fraud)::numeric                             AS total_frauds,
        SUM(is_fraud)::numeric / COUNT(*)                  AS overall_fraud_rate,
        SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END) AS total_fraud_loss
    FROM transactions_scored
),
seg_agg AS (
    SELECT
        t.risk_segment,
        COUNT(*)                                           AS txn_count,
        SUM(t.is_fraud)                                    AS fraud_count,
        ROUND(SUM(t.amount), 2)                            AS total_amount,
        ROUND(AVG(t.amount), 2)                            AS avg_amount,
        ROUND(SUM(CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END), 2) AS fraud_loss,
        ROUND(AVG(t.fraud_probability), 6)                 AS avg_fraud_probability
    FROM transactions_scored t
    GROUP BY t.risk_segment
),
scored AS (
    SELECT
        s.*,
        ROUND(s.fraud_count::numeric / s.txn_count * 100, 4)               AS fraud_rate_pct,
        ROUND((s.fraud_count::numeric / s.txn_count) / o.overall_fraud_rate, 2) AS risk_lift,
        CASE
            WHEN (s.fraud_count::numeric / s.txn_count) / o.overall_fraud_rate >= 3 THEN 'High'
            WHEN (s.fraud_count::numeric / s.txn_count) / o.overall_fraud_rate >= 1 THEN 'Medium'
            ELSE 'Low'
        END                                                                AS risk_tier,
        ROUND(s.fraud_loss / NULLIF(o.total_fraud_loss, 0) * 100, 2)       AS loss_share_pct
    FROM seg_agg s
    CROSS JOIN overall o
)
SELECT
    risk_segment,
    risk_tier,
    txn_count,
    fraud_count,
    fraud_rate_pct,
    risk_lift,
    avg_amount,
    fraud_loss,
    loss_share_pct,
    ROUND(SUM(loss_share_pct) OVER (ORDER BY fraud_loss DESC, risk_segment), 2) AS cum_loss_share_pct,
    RANK() OVER (ORDER BY fraud_rate_pct DESC) AS rate_rank,
    RANK() OVER (ORDER BY fraud_loss DESC)     AS loss_rank
FROM scored
ORDER BY fraud_loss DESC, risk_segment;

\echo '>>> 1B. Segment Totals Reconciliation Check'
SELECT
    COUNT(DISTINCT risk_segment)                           AS segment_count,
    SUM(txn_count)                                         AS total_transactions,
    SUM(fraud_count)                                       AS fraud_cases,
    ROUND(SUM(fraud_loss), 2)                              AS total_fraud_loss
FROM segment_profile;

-- -----------------------------------------------------------------------------
-- 2. 3-Hour Rolling Fraud Rate by Segment (PRD Section 10.2)
--    Uses RANGE BETWEEN 2 PRECEDING AND CURRENT ROW on integer `hour_index`
--    so missing hours do not stretch the 3-hour window.
-- -----------------------------------------------------------------------------
\echo '>>> 2. Peak 3-Hour Rolling Fraud Rate Window per Segment (txn_3h >= 100)'
WITH segment_hour AS (
    SELECT
        risk_segment,
        hour_index,
        COUNT(*)                                           AS txn_count,
        SUM(is_fraud)                                      AS fraud_count,
        SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END) AS fraud_amount
    FROM transactions_scored
    GROUP BY risk_segment, hour_index
),
rolling_3h AS (
    SELECT
        risk_segment,
        hour_index,
        hour_index % 24                                    AS hour_of_day,
        txn_count,
        fraud_count,
        ROUND(fraud_count::numeric / txn_count, 6)         AS hourly_fraud_rate,
        SUM(txn_count) OVER w3                             AS txn_3h,
        SUM(fraud_count) OVER w3                           AS fraud_3h,
        ROUND((SUM(fraud_count) OVER w3)::numeric
              / NULLIF(SUM(txn_count) OVER w3, 0), 6)      AS rolling_3h_fraud_rate,
        ROUND(AVG(fraud_count::numeric / txn_count) OVER w3, 6) AS rolling_3h_avg_of_rates,
        ROUND(SUM(fraud_amount) OVER w3, 2)                AS fraud_loss_3h
    FROM segment_hour
    WINDOW w3 AS (
        PARTITION BY risk_segment
        ORDER BY hour_index
        RANGE BETWEEN 2 PRECEDING AND CURRENT ROW
    )
),
ranked_windows AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY risk_segment
            ORDER BY rolling_3h_fraud_rate DESC, fraud_loss_3h DESC
        ) AS rn
    FROM rolling_3h
    WHERE txn_3h >= 100
)
SELECT
    risk_segment,
    hour_index,
    hour_of_day,
    txn_3h,
    fraud_3h,
    ROUND(rolling_3h_fraud_rate * 100, 4)   AS rolling_3h_fraud_rate_pct,
    ROUND(rolling_3h_avg_of_rates * 100, 4) AS rolling_3h_avg_of_rates_pct,
    fraud_loss_3h
FROM ranked_windows
WHERE rn = 1
ORDER BY rolling_3h_fraud_rate DESC;

-- -----------------------------------------------------------------------------
-- 3. Hourly & Day-Index Fraud Patterns (PRD Section 10.5 Peak Fraud Hours)
--    Note: hour_of_day is relative to the start of the 48-hour capture window.
-- -----------------------------------------------------------------------------
\echo '>>> 3A. Hourly Fraud Rate Z-Test (95% |z|>1.96 & Bonferroni |z|>3.08)'
WITH overall AS (
    SELECT SUM(is_fraud)::numeric / COUNT(*) AS p0
    FROM transactions_scored
),
by_hour AS (
    SELECT
        hour_of_day,
        COUNT(*)                                           AS n,
        SUM(is_fraud)                                      AS frauds,
        SUM(is_fraud)::numeric / COUNT(*)                  AS p_hat,
        SUM(amount) FILTER (WHERE is_fraud = 1)            AS fraud_loss,
        AVG(fraud_probability)                             AS avg_model_probability
    FROM transactions_scored
    GROUP BY hour_of_day
),
tested AS (
    SELECT
        h.*,
        o.p0,
        (h.p_hat - o.p0) / SQRT(o.p0 * (1 - o.p0) / h.n)   AS z_score
    FROM by_hour h
    CROSS JOIN overall o
)
SELECT
    hour_of_day,
    n                                                      AS transactions,
    frauds,
    ROUND(p_hat * 100, 4)                                  AS fraud_rate_pct,
    ROUND(p_hat / p0, 2)                                   AS lift_vs_overall,
    ROUND(z_score, 2)                                      AS z_score,
    CASE
        WHEN z_score >  3.08 THEN 'Elevated (Bonferroni)'
        WHEN z_score >  1.96 THEN 'Elevated (95%)'
        WHEN z_score < -1.96 THEN 'Below normal'
        ELSE 'Within normal range'
    END                                                    AS significance,
    ROUND(COALESCE(fraud_loss, 0), 2)                      AS fraud_loss,
    ROUND(avg_model_probability, 6)                        AS avg_model_probability,
    RANK() OVER (ORDER BY p_hat DESC)                      AS rate_rank,
    RANK() OVER (ORDER BY COALESCE(fraud_loss, 0) DESC)    AS loss_rank
FROM tested
ORDER BY hour_of_day;

\echo '>>> 3B. Day-Index Breakdown & Reconciliation (Day 0 vs Day 1)'
SELECT
    day_index,
    COUNT(*)                                               AS transactions,
    SUM(is_fraud)                                          AS fraud_cases,
    ROUND(SUM(is_fraud)::numeric / COUNT(*) * 100, 4)      AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS fraud_loss
FROM transactions_scored
GROUP BY day_index
ORDER BY day_index;

-- -----------------------------------------------------------------------------
-- 4. High-Value vs Low-Value & Zero-Amount Transaction Behaviour
-- -----------------------------------------------------------------------------
\echo '>>> 4. Amount Band Fraud Exposure & Loss Concentration'
WITH banded AS (
    SELECT
        CASE
            WHEN amount = 0                  THEN '1. Zero ($0.00)'
            WHEN amount <= 10                THEN '2. Micro ($0.01 - $10)'
            WHEN amount <= 50                THEN '3. Low ($10.01 - $50)'
            WHEN amount <= 200               THEN '4. Medium ($50.01 - $200)'
            WHEN amount <= 1000              THEN '5. High ($200.01 - $1,000)'
            ELSE                                  '6. Very High (>$1,000)'
        END AS amount_band,
        amount,
        is_fraud,
        fraud_probability
    FROM transactions_scored
),
band_agg AS (
    SELECT
        amount_band,
        COUNT(*)                                           AS transactions,
        SUM(is_fraud)                                      AS fraud_cases,
        ROUND(SUM(amount), 2)                              AS total_amount,
        ROUND(AVG(amount), 2)                              AS avg_amount,
        ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS fraud_loss,
        ROUND(AVG(fraud_probability), 6)                   AS avg_fraud_probability
    FROM banded
    GROUP BY amount_band
)
SELECT
    amount_band,
    transactions,
    ROUND(transactions::numeric / SUM(transactions) OVER () * 100, 2) AS txn_share_pct,
    fraud_cases,
    ROUND(fraud_cases::numeric / transactions * 100, 4)               AS fraud_rate_pct,
    total_amount,
    avg_amount,
    fraud_loss,
    ROUND(fraud_loss / NULLIF(SUM(fraud_loss) OVER (), 0) * 100, 2)   AS loss_share_pct,
    avg_fraud_probability
FROM band_agg
ORDER BY amount_band;

\echo '>>> 4B. Overall Golden Reconciliation Check'
SELECT
    COUNT(*)                                               AS total_transactions,
    SUM(is_fraud)                                          AS fraud_cases,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS total_fraud_loss
FROM transactions_scored;
