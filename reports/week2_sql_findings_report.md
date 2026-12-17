# Week 2 SQL Findings Report

**Database:** `fraud_risk_db` (PostgreSQL 16)  
**SQL Scripts:** [`../sql/00_schema.sql`](../sql/00_schema.sql), [`../sql/01_load_data.sql`](../sql/01_load_data.sql), [`../sql/02_segment_and_time_analytics.sql`](../sql/02_segment_and_time_analytics.sql), [`../sql/02b_volume_spike_detection.sql`](../sql/02b_volume_spike_detection.sql), [`../sql/02c_volume_spike_30day_production.sql`](../sql/02c_volume_spike_30day_production.sql), [`../sql/03_threshold_and_loss_analytics.sql`](../sql/03_threshold_and_loss_analytics.sql), [`../sql/04_reporting.sql`](../sql/04_reporting.sql)  
**Validation & Exports:** [`../sql/validate_w2_sql.py`](../sql/validate_w2_sql.py) → [`../reports/exports/`](../reports/exports/)

---

## 1. Golden Reconciliation Check

Loaded from [`../data/processed/transactions_scored.csv`](../data/processed/transactions_scored.csv), [`../data/processed/segment_profile.csv`](../data/processed/segment_profile.csv), and [`../data/processed/threshold_curve.csv`](../data/processed/threshold_curve.csv) via `01_load_data.sql`:

| Table / Check | Expected | PostgreSQL Result | Status |
| :--- | ---: | ---: | :---: |
| `transactions_scored` (total transactions) | 283,726 | 283,726 | PASS |
| `transactions_scored` (fraud cases, `is_fraud = 1`) | 473 (`0.1667%`) | 473 (`0.1667%`) | PASS |
| `transactions_scored` (total fraud loss) | \$58,591.39 | \$58,591.39 | PASS |
| `segment_profile` row count | 20 | 20 | PASS |
| `threshold_curve` row count | 101 | 101 | PASS |

---

## 2. Segment Risk: Fraud Rate vs. Fraud Loss (`02_segment_and_time_analytics.sql`)

- **Highest fraud-rate segments (`High` tier, `>= 3x` lift):**
  - `BRS-11`: `3.0450%` fraud rate (`18.27x` lift, `69` frauds / `2,266` txns), `\$6,240.29` fraud loss (`10.65%` of total loss).
  - `BRS-17`: `1.4603%` fraud rate (`8.76x` lift, `23` frauds / `1,575` txns), `\$463.05` fraud loss (`0.79%` of total loss).
  - `BRS-03`: `1.4357%` fraud rate (`8.61x` lift, `101` frauds / `7,035` txns), `\$11,788.58` fraud loss (`20.12%` of total loss).
  - `BRS-13`: `0.5489%` fraud rate (`3.29x` lift, `102` frauds / `18,583` txns), `\$5,493.40` fraud loss (`9.38%` of total loss).
- **Highest fraud-loss segment (`Medium` tier):**
  - `BRS-16` (`0.3535%` rate, `2.12x` lift, `10` frauds / `2,829` txns) accounts for the single largest dollar loss at `\$12,503.58` (`21.34%` of total loss) due to a high average transaction amount (`\$1,703.18`).
- **Hourly Z-test highlights (`hour_of_day` relative to capture start):** Five hours are elevated at the Bonferroni-corrected threshold (`z > 3.08`): Hours `2` (`z = 18.11`, `1.4510%` rate), `4` (`z = 10.09`, `1.0436%`), `11` (`z = 4.74`, `0.3158%`, highest hourly loss at `\$6,570.73`), `3` (`z = 4.64`, `0.4875%`), and `7` (`z = 3.15`, `0.3180%`), with Hour `5` (`z = 2.70`, `0.3681%`) elevated at the 95% threshold (`z > 1.96`).
- **W2 D2 Manual Rolling 3-Hour Validation (`BRS-11`):** Verified by hand in [`../sql/validate_w2_sql.py`](../sql/validate_w2_sql.py): `BRS-11` peaks at `hour_index = 7` (`hour_of_day = 7`) with `128` transactions and `33` frauds in the 3-hour window (`25.7812%` rolling fraud rate, `\$3,517.46` fraud loss).
- **W2 D3 Volume Spike Detection (`02b_volume_spike_detection.sql`):** Using a dense `0..47` hourly grid (`generate_series`) and a 24-hour trailing baseline, **24 volume spikes** (`>= 4.0x` baseline, `min_history_hours >= 12`, `min_volume >= 20`) were flagged. The largest spike occurred in `BRS-01` at `hour_index = 24` (`hour_of_day = 0`, `1,121` txns vs `71.7` baseline, `15.64x`, `Spike vs baseline AND vs same hour yesterday` vs `87` the prior day). The 30-day production variant is documented in [`../sql/02c_volume_spike_30day_production.sql`](../sql/02c_volume_spike_30day_production.sql).

---

## 3. Operating Threshold Recommendation (`03_threshold_and_loss_analytics.sql`)

| Threshold | Flagged | TP | FP | Precision | Recall | FPR | F1 Score | Prevented Loss | Missed Loss | Net Benefit (\$5/FP) |
| :---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: | ---: | ---: | ---: |
| `0.50` (Baseline) | 428 | 391 | 37 | 91.36% | 82.66% | 0.0131% | 0.8679 | \$43,983.36 | \$14,608.03 | \$43,798.36 |
| `0.54` / `0.55` (Optimal) | 425 | 391 | 34 | 92.00% | 82.66% | 0.0120% | **0.8708** | \$43,983.36 | \$14,608.03 | **\$43,813.36** |

- **Recommendation:** Shift the operating threshold from `0.50` to **`0.55`** (tied with `0.54` for peak F1 at `0.8708` and peak Net Benefit at `\$43,813.36`). Moving from `0.50` to `0.55` eliminates `3` false positives (`37` → `34`) and raises precision (`91.36%` → `92.00%`) while preserving identical recall (`82.66%`, `391` frauds caught) and identical prevented loss (`\$43,983.36`).

---

## 4. Prioritized Alert Queue Breakdown (`vw_alert_queue`, `risk_score >= 50`)

| Priority Tier | Rule | Alerts | Actual Frauds | False Positives | Precision | Fraud Loss Captured |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: |
| `P1 - Review now` | `risk_score >= 80` & `risk_tier = 'High'` | 284 | 275 | 9 | 96.83% | \$22,953.13 |
| `P2 - Review today` | `risk_score >= 60` (non-P1) | 136 | 112 | 24 | 82.35% | \$19,999.49 |
| `P3 - Queue` | `50 <= risk_score < 60` | 8 | 4 | 4 | 50.00% | \$1,030.74 |
| **Total (`risk_score >= 50`)** | | **428** | **391** | **37** | **91.36%** | **\$43,983.36** |
