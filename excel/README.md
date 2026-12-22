# Week 3 Excel Setup — Statistical Analysis & Risk Engine

**Target Workbook:** `excel/Fraud_Statistical_Analysis.xlsx` (Microsoft Excel for Microsoft 365 / Excel 2024 required for `TAKE`, `HSTACK`, `CHOOSECOLS`, `LET`, `FILTER`, `SORT`, `XLOOKUP`).

---

## 1. Source Files & Golden Reconciliation

Both canonical source CSVs in [`../data/processed/`](../data/processed/) were verified and reconcile to the exact Week 1/Week 2 golden baseline:

| Source File | Rows | Transactions | Fraud Cases | Total Fraud Loss |
| :--- | ---: | ---: | ---: | ---: |
| [`../data/processed/transactions_scored.csv`](../data/processed/transactions_scored.csv) | 283,726 | 283,726 | 473 (`0.1667%`) | \$58,591.39 |
| [`../data/processed/segment_profile.csv`](../data/processed/segment_profile.csv) | 20 | 283,726 | 473 (`0.1667%`) | \$58,591.39 |

*(Note: [`../reports/exports/`](../reports/exports/) also holds Week 2 query exports such as `w2_segment_summary.csv`, `w2_hourly_ztest.csv`, `w2_volume_spikes.csv`, `w2_rolling_3h_peaks.csv`, and `w2_alert_queue_summary.csv` for reference.)*

---

## 2. Excel Tables, Sheet Names & Power Query Data Types

### `tblTxn` on sheet `Data_Txn`
Source: `../data/processed/transactions_scored.csv` (`283,726` rows, `10` columns).  
*Column check:* Unused PCA features (`V1`–`V28`) and cyclical encodings (`Hour_Sin`, `Hour_Cos`) are **already excluded** from `transactions_scored.csv`. Keep all 10 columns below:

| Column Name | CSV / Python Type | Power Query / Excel Type | Notes |
| :--- | :--- | :--- | :--- |
| `txn_id` | `int64` | Whole Number | Sequential primary key (`1`..`283,726`) |
| `time_seconds` | `int64` | Whole Number | Seconds elapsed from first transaction |
| `day_index` | `int64` | Whole Number | `0` = day 1, `1` = day 2 |
| `hour_index` | `int64` | Whole Number | Absolute hour (`0`..`47`) |
| `hour_of_day` | `int64` | Whole Number | Relative hour of day (`0`..`23`) |
| `amount` | `float64` | Decimal Number | Transaction amount (`>= 0`) |
| `risk_segment` | `str` | Text | `BRS-01`..`BRS-20` |
| `is_fraud` | `int64` | Whole Number | `1` = fraud, `0` = legitimate |
| `fraud_probability` | `float64` | Decimal Number | Out-of-fold probability (`0`..`1`) |
| `risk_score` | `float64` | Decimal Number | `fraud_probability * 100` (`0.00`..`100.00`) |

### `tblSegment` on sheet `Data_Segment`
Source: `../data/processed/segment_profile.csv` (`20` rows, `10` columns). Keep all 10 columns:

| Column Name | CSV / Python Type | Power Query / Excel Type | Notes |
| :--- | :--- | :--- | :--- |
| `risk_segment` | `str` | Text | `BRS-01`..`BRS-20` (join key for `XLOOKUP`) |
| `txn_count` | `int64` | Whole Number | Transactions in segment |
| `fraud_count` | `int64` | Whole Number | Fraud cases in segment |
| `total_amount` | `float64` | Decimal Number | Sum of `amount` |
| `avg_amount` | `float64` | Decimal Number | Mean transaction `amount` |
| `fraud_loss` | `float64` | Decimal Number | Sum of `amount` where `is_fraud = 1` |
| `avg_fraud_probability` | `float64` | Decimal Number | Mean out-of-fold probability |
| `fraud_rate` | `float64` | Decimal Number | `fraud_count / txn_count` |
| `risk_lift` | `float64` | Decimal Number | `fraud_rate / overall_fraud_rate` |
| `risk_tier` | `str` | Text | `Low` (`<1x`), `Medium` (`1x–3x`), `High` (`>=3x`) |

---

## 3. Power Query Import & Reconciliation Steps

1. In `Data_Txn!A1`: **Data > Get Data > From File > From Text/CSV** → select `data/processed/transactions_scored.csv` → **Transform Data** → verify the Power Query types above → **Close & Load To... > Table > Existing worksheet (`Data_Txn!$A$1`)**.
2. Open **Table Design** and rename the table to `tblTxn`.
3. Repeat for `data/processed/segment_profile.csv` into `Data_Segment!$A$1` and rename the table to `tblSegment`.
4. Confirm golden reconciliation in Excel:
   - `=ROWS(tblTxn)` → `283,726`
   - `=SUM(tblTxn[is_fraud])` → `473`
   - `=SUMIFS(tblTxn[amount], tblTxn[is_fraud], 1)` → `58,591.39`
