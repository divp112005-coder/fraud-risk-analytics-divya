-- =============================================================================
-- 04_reporting.sql | PostgreSQL 16 Reporting Views (fraud_risk_db)
-- =============================================================================
-- Idempotent reporting views consumed by Week 3 (Excel) and Week 4 (Power BI):
--   1. vw_executive_kpis  (single-row portfolio + 0.50 baseline + 0.55 optimal)
--   2. vw_segment_summary (segment tier, volume, lift, loss share, cum share)
--   3. vw_hourly_risk     (hour_of_day volume, fraud count, rate, fraud loss)
--   4. vw_alert_queue     (prioritized P1/P2/P3 queue for risk_score >= 50)
-- =============================================================================

DROP VIEW IF EXISTS vw_executive_kpis CASCADE;
DROP VIEW IF EXISTS vw_segment_summary CASCADE;
DROP VIEW IF EXISTS vw_hourly_risk CASCADE;
DROP VIEW IF EXISTS vw_alert_queue CASCADE;

-- -----------------------------------------------------------------------------
-- 1. vw_executive_kpis (single-row executive summary)
-- -----------------------------------------------------------------------------
CREATE VIEW vw_executive_kpis AS
WITH txn_totals AS (
    SELECT
        COUNT(*)                                                    AS total_transactions,
        SUM(is_fraud)                                               AS fraud_cases,
        ROUND(SUM(is_fraud)::numeric / COUNT(*) * 100, 4)           AS fraud_rate_pct,
        ROUND(SUM(amount), 2)                                       AS total_volume_amount,
        ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2) AS total_fraud_loss
    FROM transactions_scored
),
t50 AS (
    SELECT
        flagged                                                     AS flagged_050,
        tp                                                          AS tp_050,
        fp                                                          AS fp_050,
        ROUND(precision * 100, 2)                                   AS precision_pct_050,
        ROUND(recall * 100, 2)                                      AS recall_pct_050,
        ROUND(fpr * 100, 4)                                         AS fpr_pct_050,
        prevented_loss                                              AS prevented_loss_050,
        missed_loss                                                 AS missed_loss_050
    FROM threshold_curve
    WHERE threshold = 0.50
),
t55 AS (
    SELECT
        flagged                                                     AS flagged_055,
        tp                                                          AS tp_055,
        fp                                                          AS fp_055,
        ROUND(precision * 100, 2)                                   AS precision_pct_055,
        ROUND(recall * 100, 2)                                      AS recall_pct_055,
        ROUND(fpr * 100, 4)                                         AS fpr_pct_055,
        prevented_loss                                              AS prevented_loss_055,
        missed_loss                                                 AS missed_loss_055
    FROM threshold_curve
    WHERE threshold = 0.55
)
SELECT
    tx.*,
    t50.*,
    t55.*
FROM txn_totals tx
CROSS JOIN t50
CROSS JOIN t55;

-- -----------------------------------------------------------------------------
-- 2. vw_segment_summary (segment performance, lift & cumulative loss share)
-- -----------------------------------------------------------------------------
CREATE VIEW vw_segment_summary AS
WITH base AS (
    SELECT
        risk_segment,
        risk_tier,
        txn_count,
        fraud_count,
        ROUND(fraud_rate * 100, 4)                                  AS fraud_rate_pct,
        ROUND(risk_lift, 2)                                         AS risk_lift,
        ROUND(avg_amount, 2)                                        AS avg_amount,
        fraud_loss,
        ROUND(fraud_loss / NULLIF(SUM(fraud_loss) OVER (), 0) * 100, 2) AS loss_share_pct
    FROM segment_profile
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
    ROUND(SUM(loss_share_pct) OVER (ORDER BY fraud_loss DESC, risk_segment), 2) AS cum_loss_share_pct
FROM base;

-- -----------------------------------------------------------------------------
-- 3. vw_hourly_risk (hour_of_day relative to start of 48-hour capture window)
-- -----------------------------------------------------------------------------
CREATE VIEW vw_hourly_risk AS
SELECT
    hour_of_day,
    COUNT(*)                                                        AS txn_count,
    SUM(is_fraud)                                                   AS fraud_count,
    ROUND(SUM(is_fraud)::numeric / COUNT(*) * 100, 4)               AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END), 2)    AS fraud_loss,
    ROUND(AVG(fraud_probability), 6)                                AS avg_fraud_probability
FROM transactions_scored
GROUP BY hour_of_day;

-- -----------------------------------------------------------------------------
-- 4. vw_alert_queue (prioritized P1/P2/P3 review queue for risk_score >= 50)
-- -----------------------------------------------------------------------------
CREATE VIEW vw_alert_queue AS
SELECT
    t.txn_id,
    t.time_seconds,
    t.day_index,
    t.hour_index,
    t.hour_of_day,
    t.risk_segment,
    sp.risk_tier,
    ROUND(sp.fraud_rate * 100, 4)                                   AS segment_fraud_rate_pct,
    t.amount,
    t.fraud_probability,
    t.risk_score,
    t.is_fraud,
    CASE
        WHEN t.risk_score >= 80 AND sp.risk_tier = 'High' THEN 'P1 - Review now'
        WHEN t.risk_score >= 60                           THEN 'P2 - Review today'
        ELSE                                                   'P3 - Queue'
    END                                                             AS priority
FROM transactions_scored t
JOIN segment_profile sp USING (risk_segment)
WHERE t.risk_score >= 50.00;
