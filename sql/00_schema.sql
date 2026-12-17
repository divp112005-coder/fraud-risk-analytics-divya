-- =============================================================================
-- 00_schema.sql | PostgreSQL 16 Schema for Predictive Fraud Analytics
-- =============================================================================
-- Source files (Week 1 outputs in data/processed/):
--   1. transactions_scored.csv  (283,726 rows)
--   2. segment_profile.csv      (20 rows)
--   3. threshold_curve.csv      (101 rows)
--
-- Golden Reconciliation Targets (must match Week 1 Python, Week 3 Excel, Week 4 BI):
--   * Transactions (clean) : 283,726
--   * Fraud count          : 473 (0.1667%)
--   * Total fraud loss     : $58,591.39
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Drop existing tables (idempotent)
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS transactions_scored CASCADE;
DROP TABLE IF EXISTS segment_profile CASCADE;
DROP TABLE IF EXISTS threshold_curve CASCADE;

-- -----------------------------------------------------------------------------
-- 2. transactions_scored (grain: 1 row per deduplicated transaction)
-- -----------------------------------------------------------------------------
CREATE TABLE transactions_scored (
    txn_id              BIGINT          PRIMARY KEY,
    time_seconds        INTEGER         NOT NULL CHECK (time_seconds >= 0),
    day_index           SMALLINT        NOT NULL CHECK (day_index >= 0),
    hour_index          SMALLINT        NOT NULL CHECK (hour_index BETWEEN 0 AND 47),
    hour_of_day         SMALLINT        NOT NULL CHECK (hour_of_day BETWEEN 0 AND 23),
    amount              NUMERIC(12, 2)  NOT NULL CHECK (amount >= 0),
    risk_segment        VARCHAR(10)     NOT NULL,
    is_fraud            SMALLINT        NOT NULL CHECK (is_fraud IN (0, 1)),
    fraud_probability   NUMERIC(8, 6)   NOT NULL CHECK (fraud_probability BETWEEN 0 AND 1),
    risk_score          NUMERIC(6, 2)   NOT NULL CHECK (risk_score BETWEEN 0 AND 100)
);

-- -----------------------------------------------------------------------------
-- 3. segment_profile (grain: 1 row per Behavioural Risk Segment BRS-01..BRS-20)
-- -----------------------------------------------------------------------------
CREATE TABLE segment_profile (
    risk_segment            VARCHAR(10)     PRIMARY KEY,
    txn_count               INTEGER         NOT NULL CHECK (txn_count >= 0),
    fraud_count             INTEGER         NOT NULL CHECK (fraud_count >= 0),
    total_amount            NUMERIC(14, 2)  NOT NULL CHECK (total_amount >= 0),
    avg_amount              NUMERIC(12, 6)  NOT NULL CHECK (avg_amount >= 0),
    fraud_loss              NUMERIC(14, 2)  NOT NULL CHECK (fraud_loss >= 0),
    avg_fraud_probability   NUMERIC(10, 6)  NOT NULL CHECK (avg_fraud_probability BETWEEN 0 AND 1),
    fraud_rate              NUMERIC(10, 6)  NOT NULL CHECK (fraud_rate BETWEEN 0 AND 1),
    risk_lift               NUMERIC(10, 6)  NOT NULL CHECK (risk_lift >= 0),
    risk_tier               VARCHAR(10)     NOT NULL CHECK (risk_tier IN ('Low', 'Medium', 'High'))
);

-- -----------------------------------------------------------------------------
-- 4. threshold_curve (grain: 1 row per probability cut-off 0.00..1.00)
-- -----------------------------------------------------------------------------
CREATE TABLE threshold_curve (
    threshold       NUMERIC(4, 2)   PRIMARY KEY CHECK (threshold BETWEEN 0 AND 1),
    flagged         INTEGER         NOT NULL CHECK (flagged >= 0),
    tp              INTEGER         NOT NULL CHECK (tp >= 0),
    fp              INTEGER         NOT NULL CHECK (fp >= 0),
    fn              INTEGER         NOT NULL CHECK (fn >= 0),
    tn              INTEGER         NOT NULL CHECK (tn >= 0),
    precision       NUMERIC(8, 6)   NULL CHECK (precision IS NULL OR (precision BETWEEN 0 AND 1)),
    recall          NUMERIC(8, 6)   NOT NULL CHECK (recall BETWEEN 0 AND 1),
    fpr             NUMERIC(10, 8)  NOT NULL CHECK (fpr BETWEEN 0 AND 1),
    prevented_loss  NUMERIC(14, 2)  NOT NULL CHECK (prevented_loss >= 0),
    missed_loss     NUMERIC(14, 2)  NOT NULL CHECK (missed_loss >= 0)
);

-- -----------------------------------------------------------------------------
-- 5. Indexes for analytical queries, rolling windows, and BI filtering
-- -----------------------------------------------------------------------------
CREATE INDEX idx_txn_segment_hour ON transactions_scored (risk_segment, hour_index);
CREATE INDEX idx_txn_hour_of_day  ON transactions_scored (hour_of_day);
CREATE INDEX idx_txn_is_fraud     ON transactions_scored (is_fraud);
CREATE INDEX idx_txn_fraud_prob   ON transactions_scored (fraud_probability);
CREATE INDEX idx_seg_risk_tier    ON segment_profile (risk_tier);

-- -----------------------------------------------------------------------------
-- 6. Client-side load commands (run in psql from repository root)
-- -----------------------------------------------------------------------------
-- \copy transactions_scored FROM 'data/processed/transactions_scored.csv' WITH (FORMAT csv, HEADER true);
-- \copy segment_profile     FROM 'data/processed/segment_profile.csv'     WITH (FORMAT csv, HEADER true);
-- \copy threshold_curve     FROM 'data/processed/threshold_curve.csv'     WITH (FORMAT csv, HEADER true);
-- ANALYZE transactions_scored;
-- ANALYZE segment_profile;
-- ANALYZE threshold_curve;

-- -----------------------------------------------------------------------------
-- 7. Golden Reconciliation Check (run after loading data)
--    Expected: transactions = 283726 | fraud_count = 473 | total_fraud_loss = 58591.39
-- -----------------------------------------------------------------------------
-- SELECT
--     COUNT(*)                                            AS transactions,
--     SUM(is_fraud)                                       AS fraud_count,
--     SUM(CASE WHEN is_fraud = 1 THEN amount ELSE 0 END)  AS total_fraud_loss
-- FROM transactions_scored;
