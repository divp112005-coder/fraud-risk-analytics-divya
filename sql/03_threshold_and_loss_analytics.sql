-- =============================================================================
-- 03_threshold_and_loss_analytics.sql | PostgreSQL 16 (fraud_risk_db)
-- =============================================================================
-- Covers Week 2 threshold, loss, and alerting queue analytics:
--   1. Operating Threshold Trade-Offs (threshold_curve) & Delta vs Default 0.50
--   2. Optimal Thresholds by F1 Score & Net Benefit ($5/alert review cost)
--   3. Direct Confusion Matrix & Loss Reconciliation (transactions_scored vs curve)
--   4. Prioritized Alerting Queue (P1/P2/P3) & Top 50 Suspicious Transactions
--
-- Golden Reconciliation Baseline:
--   * Total transactions : 283,726 (TP + FP + FN + TN)
--   * Fraud cases        : 473     (TP + FN)
--   * Total fraud loss   : $58,591.39 (prevented_loss + missed_loss)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Operating Threshold Trade-Offs & Delta vs Default 0.50
-- -----------------------------------------------------------------------------
\echo '>>> 1. Key Operating Thresholds (0.10 to 0.90) vs Default 0.50 Baseline'
WITH baseline_50 AS (
    SELECT
        flagged        AS flagged_50,
        fp             AS fp_50,
        recall         AS recall_50,
        prevented_loss AS prevented_50
    FROM threshold_curve
    WHERE threshold = 0.50
)
SELECT
    tc.threshold,
    tc.flagged,
    tc.flagged - b.flagged_50                                        AS flagged_vs_50,
    tc.tp,
    tc.fp,
    tc.fn,
    tc.tn,
    ROUND(tc.precision * 100, 2)                                     AS precision_pct,
    ROUND(tc.recall * 100, 2)                                        AS recall_pct,
    ROUND(tc.fpr * 100, 4)                                           AS fpr_pct,
    ROUND(2 * tc.precision * tc.recall
          / NULLIF(tc.precision + tc.recall, 0), 4)                  AS f1_score,
    ROUND(tc.flagged::numeric / (tc.tp + tc.fp + tc.fn + tc.tn) * 1000, 2) AS alerts_per_1k_txns,
    tc.prevented_loss,
    tc.missed_loss,
    ROUND(tc.prevented_loss / NULLIF(tc.prevented_loss + tc.missed_loss, 0) * 100, 2) AS loss_capture_pct,
    ROUND(tc.prevented_loss - (tc.fp * 5.00), 2)                     AS net_benefit_at_5_usd
FROM threshold_curve tc
CROSS JOIN baseline_50 b
WHERE tc.threshold IN (0.10, 0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 0.90)
ORDER BY tc.threshold;

-- -----------------------------------------------------------------------------
-- 2. Optimal Threshold Candidates (Max F1 Score & Max Net Benefit)
-- -----------------------------------------------------------------------------
\echo '>>> 2. Top 5 Thresholds Ranked by F1 Score and Net Benefit ($5/FP alert)'
WITH metrics AS (
    SELECT
        threshold,
        flagged,
        tp,
        fp,
        fn,
        ROUND(precision * 100, 2)                                    AS precision_pct,
        ROUND(recall * 100, 2)                                       AS recall_pct,
        ROUND(fpr * 100, 4)                                          AS fpr_pct,
        ROUND(2 * precision * recall / NULLIF(precision + recall, 0), 4) AS f1_score,
        prevented_loss,
        missed_loss,
        ROUND(prevented_loss - (fp * 5.00), 2)                       AS net_benefit
    FROM threshold_curve
    WHERE threshold BETWEEN 0.05 AND 0.95
)
SELECT
    threshold,
    flagged,
    tp,
    fp,
    precision_pct,
    recall_pct,
    fpr_pct,
    f1_score,
    prevented_loss,
    net_benefit,
    RANK() OVER (ORDER BY f1_score DESC)                             AS f1_rank,
    RANK() OVER (ORDER BY net_benefit DESC)                          AS net_benefit_rank
FROM metrics
ORDER BY f1_score DESC, net_benefit DESC
LIMIT 10;

-- -----------------------------------------------------------------------------
-- 3. Direct SQL Confusion Matrix & Loss Reconciliation (transactions_scored)
--    Verifies that transactions_scored reproduces threshold_curve exactly.
-- -----------------------------------------------------------------------------
\echo '>>> 3. Direct Reconciliation: transactions_scored vs threshold_curve (0.30, 0.50, 0.70)'
WITH thresholds AS (
    SELECT UNNEST(ARRAY[0.30, 0.50, 0.70])::numeric(4,2) AS threshold
),
calc AS (
    SELECT
        th.threshold,
        COUNT(*) FILTER (WHERE t.fraud_probability >= th.threshold)                         AS flagged,
        COUNT(*) FILTER (WHERE t.fraud_probability >= th.threshold AND t.is_fraud = 1)      AS tp,
        COUNT(*) FILTER (WHERE t.fraud_probability >= th.threshold AND t.is_fraud = 0)      AS fp,
        COUNT(*) FILTER (WHERE t.fraud_probability <  th.threshold AND t.is_fraud = 1)      AS fn,
        COUNT(*) FILTER (WHERE t.fraud_probability <  th.threshold AND t.is_fraud = 0)      AS tn,
        ROUND(COALESCE(SUM(t.amount) FILTER (WHERE t.fraud_probability >= th.threshold AND t.is_fraud = 1), 0), 2) AS prevented_loss,
        ROUND(COALESCE(SUM(t.amount) FILTER (WHERE t.fraud_probability <  th.threshold AND t.is_fraud = 1), 0), 2) AS missed_loss
    FROM thresholds th
    CROSS JOIN transactions_scored t
    GROUP BY th.threshold
)
SELECT
    c.threshold,
    c.flagged,
    c.tp,
    c.fp,
    c.fn,
    c.tn,
    (c.tp + c.fp + c.fn + c.tn)                                      AS total_txns_check,
    (c.tp + c.fn)                                                    AS total_frauds_check,
    c.prevented_loss,
    c.missed_loss,
    (c.prevented_loss + c.missed_loss)                               AS total_loss_check,
    CASE
        WHEN c.flagged = tc.flagged
         AND c.tp = tc.tp
         AND c.fp = tc.fp
         AND c.prevented_loss = tc.prevented_loss
         AND (c.tp + c.fp + c.fn + c.tn) = 283726
         AND (c.tp + c.fn) = 473
         AND (c.prevented_loss + c.missed_loss) = 58591.39
        THEN 'PASS'
        ELSE 'FAIL'
    END                                                              AS curve_reconciliation
FROM calc c
JOIN threshold_curve tc USING (threshold)
ORDER BY c.threshold;

-- -----------------------------------------------------------------------------
-- 4. High-Risk Transaction Prioritization & Alerting Queue (risk_score >= 50)
--    Priority rules aligned with Week 3 Excel Top 50 engine (PRD Section 11.3):
--      * P1 - Review now   : risk_score >= 80 AND segment risk_tier = 'High'
--      * P2 - Review today : risk_score >= 60 (and not P1)
--      * P3 - Queue        : risk_score >= 50 (and < 60)
-- -----------------------------------------------------------------------------
\echo '>>> 4A. Alert Queue Summary by Priority Tier (at risk_score >= 50)'
WITH queued AS (
    SELECT
        t.txn_id,
        t.hour_of_day,
        t.risk_segment,
        sp.risk_tier,
        t.amount,
        t.fraud_probability,
        t.risk_score,
        t.is_fraud,
        CASE
            WHEN t.risk_score >= 80 AND sp.risk_tier = 'High' THEN 'P1 - Review now'
            WHEN t.risk_score >= 60                           THEN 'P2 - Review today'
            ELSE                                                   'P3 - Queue'
        END AS priority
    FROM transactions_scored t
    JOIN segment_profile sp USING (risk_segment)
    WHERE t.risk_score >= 50.00
)
SELECT
    priority,
    COUNT(*)                                                         AS alert_count,
    SUM(is_fraud)                                                    AS actual_frauds,
    COUNT(*) - SUM(is_fraud)                                         AS false_positives,
    ROUND(SUM(is_fraud)::numeric / COUNT(*) * 100, 2)                AS precision_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2)     AS fraud_loss_captured
FROM queued
GROUP BY priority
ORDER BY priority;

\echo '>>> 4B. Top 50 Highest-Risk Transactions for Immediate Analyst Review'
SELECT
    ROW_NUMBER() OVER (ORDER BY t.risk_score DESC, t.amount DESC)    AS rank,
    t.txn_id,
    t.hour_of_day,
    t.risk_segment,
    sp.risk_tier,
    ROUND(sp.fraud_rate * 100, 4)                                    AS segment_fraud_rate_pct,
    t.amount,
    t.fraud_probability,
    t.risk_score,
    t.is_fraud,
    CASE
        WHEN t.risk_score >= 80 AND sp.risk_tier = 'High' THEN 'P1 - Review now'
        WHEN t.risk_score >= 60                           THEN 'P2 - Review today'
        ELSE                                                   'P3 - Queue'
    END                                                              AS priority
FROM transactions_scored t
JOIN segment_profile sp USING (risk_segment)
WHERE t.risk_score >= 50.00
ORDER BY t.risk_score DESC, t.amount DESC
LIMIT 50;
