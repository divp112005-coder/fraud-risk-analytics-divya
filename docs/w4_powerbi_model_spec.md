# Week 4 Power BI Star Schema & DAX Specification

**Target File:** `dashboard/Risk_Command_Dashboard.pbix` (+ PDF export)  
**Golden Reconciliation Baseline:** `283,726` transactions | `473` fraud cases (`0.1667%`) | `58,591.39` total fraud loss

---

## 1. Star Schema & Table Relationships

Connect Power BI Desktop either to PostgreSQL (`fraud_risk_db` views via `sql/w4_load_and_reconcile.sql`) or directly to the processed CSVs in `data/processed/` and `reports/exports/`.

| Model Table | Source | Grain | Role | Relationship |
| :--- | :--- | :--- | :--- | :--- |
| `fraud_txn` | `vw_fraud_txn_bi` or `data/processed/transactions_scored.csv` | 1 row per transaction (`283,726` rows) | Fact | Many-to-one (`* : 1`) to `DimSegment` and `DimHour` |
| `DimSegment` | `segment_profile` (`data/processed/segment_profile.csv`) | 1 row per Behavioural Risk Segment (`20` rows, `BRS-01`–`BRS-20`) | Dimension | `DimSegment[risk_segment]` (`1`) → `fraud_txn[risk_segment]` (`*`), single cross-filter |
| `DimHour` | Calculated table `GENERATESERIES(0, 23, 1)` | 1 row per relative hour (`24` rows, `0`–`23`) | Dimension | `DimHour[hour_of_day]` (`1`) → `fraud_txn[hour_of_day]` (`*`), single cross-filter |
| `ThresholdCurve` | `threshold_curve` (`data/processed/threshold_curve.csv`) | 1 row per threshold (`101` rows, `0.00`–`1.00`) | Disconnected | **No relationship** (drives the trade-off line chart) |
| `VolumeSpikes` | `vw_volume_spikes` or `reports/exports/w2_volume_spikes.csv` | 1 row per flagged spike (`24` rows) | Supporting | `DimSegment[risk_segment]` (`1`) → `VolumeSpikes[risk_segment]` (`*`), single cross-filter |

```text
   DimSegment (1) ────────< (*) fraud_txn (*) >──────── (1) DimHour
        │
        └────────< (*) VolumeSpikes

   [Disconnected] ThresholdCurve    [Disconnected] What-If Parameters
```

> **Design rule:** Never implement threshold flags as **calculated columns** on `fraud_txn`—calculated columns are evaluated once at refresh and ignore slicer selections. Every threshold-dependent KPI must be a **DAX measure**.

---

## 2. What-If Parameters (Modeling > New Parameter > Numeric Range)

1. **`Fraud Probability Threshold`**
   - Data type: Decimal number | Min: `0` | Max: `1` | Increment: `0.01` | Default: `0.50`
   - Style: Single value slider; sync across all 3 dashboard pages (`View > Sync slicers`).
2. **`Review Cost per Alert`**
   - Data type: Whole number | Min: `0` | Max: `50` | Increment: `1` | Default: `5`

---

## 3. Core DAX Measures (in dedicated `_Measures` table)

### Base Measures
```dax
Total Transactions = COUNTROWS ( fraud_txn )

Actual Fraud Count =
CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[is_fraud] = 1 ) + 0

Total Fraud Loss =
CALCULATE ( SUM ( fraud_txn[amount] ), fraud_txn[is_fraud] = 1 ) + 0

Fraud Rate % =
DIVIDE ( [Actual Fraud Count], [Total Transactions] )

Fraud Loss Share of Volume % =
DIVIDE ( [Total Fraud Loss], SUM ( fraud_txn[amount] ) )
```

### Threshold-Driven Confusion Matrix & KPI Measures
```dax
Threshold =
SELECTEDVALUE ( 'Fraud Probability Threshold'[Fraud Probability Threshold], 0.50 )

Flagged Transactions =
VAR t = [Threshold]
RETURN CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[fraud_probability] >= t ) + 0

True Positives =
VAR t = [Threshold]
RETURN CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[is_fraud] = 1, fraud_txn[fraud_probability] >= t ) + 0

False Positives =
VAR t = [Threshold]
RETURN CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[is_fraud] = 0, fraud_txn[fraud_probability] >= t ) + 0

False Negatives =
VAR t = [Threshold]
RETURN CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[is_fraud] = 1, fraud_txn[fraud_probability] < t ) + 0

True Negatives =
VAR t = [Threshold]
RETURN CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[is_fraud] = 0, fraud_txn[fraud_probability] < t ) + 0

Precision = DIVIDE ( [True Positives], [Flagged Transactions] )
Recall = DIVIDE ( [True Positives], [True Positives] + [False Negatives] )
False Positive Rate = DIVIDE ( [False Positives], [False Positives] + [True Negatives] )
F1 Score = DIVIDE ( 2 * [Precision] * [Recall], [Precision] + [Recall] )

Prevented Fraud Loss =
VAR t = [Threshold]
RETURN CALCULATE ( SUM ( fraud_txn[amount] ), fraud_txn[is_fraud] = 1, fraud_txn[fraud_probability] >= t ) + 0

Missed Fraud Loss = [Total Fraud Loss] - [Prevented Fraud Loss]
Loss Capture Rate = DIVIDE ( [Prevented Fraud Loss], [Total Fraud Loss] )
Alerts per 1,000 Transactions = DIVIDE ( [Flagged Transactions], [Total Transactions] ) * 1000

Net Benefit =
[Prevented Fraud Loss] - [False Positives] * [Review Cost per Alert Value]

Flagged @ 0.50 =
CALCULATE ( COUNTROWS ( fraud_txn ), fraud_txn[fraud_probability] >= 0.50 )

Flagged Change vs 0.50 = [Flagged Transactions] - [Flagged @ 0.50]

Is Flagged =
IF ( MAX ( fraud_txn[fraud_probability] ) >= [Threshold], 1, 0 )
```

---

## 4. Parity Validation Against Python

Run `python scripts/w4_parity_thresholds.py` to generate `reports/exports/w4_parity_thresholds.csv` and `.json`. When moving the Power BI slider to `0.30`, `0.50`, and `0.70`, every KPI card must match the parity script and `threshold_curve.csv` exactly.
