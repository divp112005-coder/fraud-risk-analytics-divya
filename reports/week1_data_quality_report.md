# Week 1 Data Quality & Risk Scoring Report

**Project:** Predictive Fraud Analytics & Behavioural Risk Segmentation  
**Source Dataset:** Kaggle Credit Card Fraud Detection (`data/raw/creditcard.csv`)  
**Notebooks:** `../notebooks/01_data_preparation.ipynb`, `../notebooks/02_risk_scoring.ipynb`

---

## 1. Data Quality Audit & De-duplication Summary

Audited in `../notebooks/01_data_preparation.ipynb` (Cells 3–4) and persisted to [`../data/processed/data_quality_audit.json`](../data/processed/data_quality_audit.json).

| Audit Metric | Value | Notes |
| :--- | ---: | :--- |
| Raw rows (`rows_raw`) | 284,807 | Matches Kaggle published row count |
| Missing values (`missing_values`) | 0 | No imputation required |
| Exact duplicate rows (`duplicate_rows`) | 1,081 | Removed before splitting to prevent train/test leakage |
| Raw fraud rows (`fraud_rows`) | 492 | 0.1727% raw fraud rate |
| Duplicates removed (`duplicates_removed`) | 1,081 | Included 19 duplicate fraud rows (`492 - 473`) |
| Clean rows (`rows_clean`) | 283,726 | Assigned sequential `txn_id` (`1` to `283,726`) |
| Clean fraud rows (`fraud_rows_clean`) | 473 | 0.1667% clean fraud rate |
| Zero-amount rows (`zero_amount_rows`) | 1,825 | Retained (e.g., card verification / zero-value authorisations) |
| Maximum transaction amount (`max_amount`) | \$25,691.16 | Strong right skew |
| Capture time span (`time_span_hours`) | 48.0 | Roughly two days of card transactions |
| Total fraud loss (clean) | \$58,591.39 | Sum of `Amount` where `Class = 1` |

---

## 2. Feature Engineering & Leakage-Free Preprocessing

- **Time Features (`Hour_Index`, `Hour_of_Day`, `Hour_Sin`, `Hour_Cos`):** `Time` measures seconds elapsed since the first transaction in the 48-hour capture window rather than wall-clock time. `Hour_Index = Time // 3600` (`0`–`47`) and `Hour_of_Day = Hour_Index % 24` (`0`–`23`, relative hour of day) are paired with cyclical encodings (`Hour_Sin`, `Hour_Cos`) so hour 23 is adjacent to hour 0.
- **Behavioural Risk Segments (`BRS-01`–`BRS-20`):** Because no merchant or cardholder IDs exist, 20 behavioural segments were derived by fitting `MiniBatchKMeans(n_clusters=20, batch_size=4096, n_init=10, random_state=42)` on `V1`–`V28` **without** `Class`, preventing label leakage.
- **Stratified 80/20 Split & Leakage-Free Pipeline:** Data was split 80/20 (`stratify=y`, `random_state=42`) prior to any scaling or resampling. In `02_risk_scoring.ipynb`, `RobustScaler` (on `Amount` and `Time`, resistant to extreme outliers) and `SMOTE(sampling_strategy=0.10, random_state=42)` are wrapped inside `imblearn.pipeline.Pipeline` so both are fitted strictly on training folds during 5-fold stratified CV.

---

## 3. 5-Fold Stratified CV Model Comparison

Evaluated via `StratifiedKFold(n_splits=5, shuffle=True, random_state=42)` using out-of-fold probabilities (`oof_prob`):

| Model | PR-AUC (Primary) | ROC-AUC |
| :--- | :---: | :---: |
| `HistGradientBoostingClassifier` | **0.8477** | **0.9852** |
| `LogisticRegression` | 0.7384 | 0.9779 |

**Justification:** `HistGradientBoostingClassifier` is selected as the winning model, outperforming `LogisticRegression` by `+0.1093` on **PR-AUC** (`0.8477` vs `0.7384`). PR-AUC is prioritised over ROC-AUC and accuracy because with `0.1667%` fraud, accuracy exceeds `99.8%` even for a naive all-legitimate classifier and ROC-AUC is inflated by ~283k true negatives, whereas PR-AUC directly measures ranking quality on the rare fraud class.

---

## 4. Key Operating Thresholds & Top Behavioural Risk Segments

### Key Operating Thresholds ([`../data/processed/threshold_curve.csv`](../data/processed/threshold_curve.csv))

| Threshold | Flagged | TP | FP | Precision | Recall | FPR | Prevented Loss | Missed Loss |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 0.30 | 445 | 394 | 51 | 88.54% (0.885393) | 83.30% (0.832981) | 0.0180% (0.000180) | \$43,995.21 | \$14,596.18 |
| 0.50 | 428 | 391 | 37 | 91.36% (0.913551) | 82.66% (0.826638) | 0.0131% (0.000131) | \$43,983.36 | \$14,608.03 |
| 0.70 | 415 | 385 | 30 | 92.77% (0.927711) | 81.40% (0.813953) | 0.0106% (0.000106) | \$42,701.30 | \$15,890.09 |

### Top Behavioural Risk Segments ([`../data/processed/segment_profile.csv`](../data/processed/segment_profile.csv))

Four segments exceed `>= 3x` the overall fraud rate (`0.1667%`) and are classified as **High** risk tier:

| Segment | Transactions | Fraud Count | Fraud Rate | Risk Lift | Avg Amount | Fraud Loss | Risk Tier |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `BRS-11` | 2,266 | 69 | 3.0450% | 18.27x | \$25.17 | \$6,240.29 | High |
| `BRS-17` | 1,575 | 23 | 1.4603% | 8.76x | \$107.34 | \$463.05 | High |
| `BRS-03` | 7,035 | 101 | 1.4357% | 8.61x | \$44.87 | \$11,788.58 | High |
| `BRS-13` | 18,583 | 102 | 0.5489% | 3.29x | \$35.37 | \$5,493.40 | High |

*Note:* `BRS-16` (`Medium` tier, `2.12x` lift, `10` frauds) carries the highest total fraud loss (`\$12,503.58`) due to high-value transactions (`\$1,703.18` average amount).

---

## 5. Golden Reconciliation Table

Baseline totals from `02_risk_scoring.ipynb` (Cell 5) that must match Week 2 (SQL), Week 3 (Excel), and Week 4 (Power BI) exactly:

| Metric | Value |
| :--- | :--- |
| Transactions (clean) | `283,726` |
| Fraud count | `473` (`0.1667%`) |
| Total fraud loss | `\$58,591.39` |
