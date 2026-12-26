# Predictive Fraud Analytics & Behavioural Risk Segmentation

An end-to-end payments risk analytics product built for Visa's Payments Risk & Fraud Operations capstone. It combines leak-free Python fraud scoring and behavioural clustering, relational SQL risk monitoring, formal statistical testing and triage in Excel 365, and an interactive Risk Command Dashboard.

## Architecture & Recommended Stack

- **Data Prep & Modelling:** Python 3.10+ (`pandas`, `scikit-learn`, `imbalanced-learn`, `pyarrow`)
- **Relational Risk Layer:** PostgreSQL 15+ (recommended)
- **Statistical Analysis & Triage:** Microsoft Excel 365 (`LET`, `FILTER`, `SORT`, `TAKE`, `HSTACK`, `XLOOKUP`)
- **Executive Dashboard:** Power BI Desktop (recommended)

## Repository Structure

```text
fraud-risk-analytics-divya/
├── README.md
├── requirements.txt
├── .gitignore
├── data/
│   ├── raw/                  <- Place creditcard.csv here (git-ignored)
│   └── processed/            <- Parquet & CSV outputs from notebooks
├── notebooks/
│   ├── 01_data_preparation.ipynb
│   └── 02_risk_scoring.ipynb
├── models/                   <- Saved scaler, K-Means, and scoring pipeline
├── sql/                      <- Schema, load script, 3 risk queries, reporting views
├── excel/                    <- Fraud_Statistical_Analysis.xlsx
├── dashboard/                <- Risk Command Dashboard (.pbix) + PDF export
└── reports/
    └── screenshots/          <- Evidence screenshots for each week
```

## Setup & How to Run

1. **Create and activate virtual environment (Windows PowerShell):**
   ```powershell
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
2. **Download the dataset:**
   Download `creditcard.csv` from [Kaggle Credit Card Fraud Detection](https://www.kaggle.com/datasets/mlg-ulb/creditcardfraud) and save it to `data/raw/creditcard.csv`.
3. **Week 1 (Python):**
   Run `notebooks/01_data_preparation.ipynb` top-to-bottom, then `notebooks/02_risk_scoring.ipynb`.
4. **Week 2 (SQL):**
   Execute `sql/00_schema_and_load.sql` and the analytical queries in PostgreSQL.
5. **Week 3 (Excel):**
   Refresh `excel/Fraud_Statistical_Analysis.xlsx` from `data/processed/transactions_scored.csv` and `segment_profile.csv`.
6. **Week 4 (Power BI):**
   Open `dashboard/fraud_risk_dashboard.pbix`, refresh data from PostgreSQL, and verify the threshold slider (`0.30`, `0.50`, `0.70`) against `w4_parity_thresholds.csv`.

## Golden Numbers (Reconciliation Baseline)

Confirmed from `02_risk_scoring.ipynb` (Cell 5):

| Metric | Value |
| :--- | :--- |
| Transactions (clean) | `283,726` |
| Fraud count | `473` (`0.1667%`) |
| Total fraud loss | `\$58,591.39` |

## Key Findings (Week 1)

- **Winning Model:** `HistGradientBoostingClassifier` achieved **PR-AUC = 0.8477** and **ROC-AUC = 0.9852** in 5-fold stratified CV, outperforming `LogisticRegression` (`PR-AUC = 0.7384`, `ROC-AUC = 0.9779`).
- **Threshold Trade-Offs:** Moving from `0.50` to `0.30` flags 17 more transactions (`428` → `445`), catching 3 more frauds (`391` → `394`, recall `82.66%` → `83.30%`) at `88.54%` precision (`0.0180%` FPR) and preventing `\$43,995.21` in fraud loss. At `0.70`, precision rises to `92.77%` (`415` flagged) with `81.40%` recall (`\$42,701.30` prevented).
- **High-Risk Behavioural Segments (`>= 3x` lift):** `BRS-11` (`18.27x` lift, `3.05%` fraud rate, `\$6,240.29` loss), `BRS-17` (`8.76x` lift, `1.46%` rate, `\$463.05` loss), `BRS-03` (`8.61x` lift, `1.44%` rate, `\$11,788.58` loss), and `BRS-13` (`3.29x` lift, `0.55%` rate, `\$5,493.40` loss).

## Key Findings (Weeks 2–4)

### Week 2 — Relational Risk Monitoring (PostgreSQL)
- Loaded and reconciled `283,726` clean transactions, `473` actual frauds, and `$58,591.39` total fraud loss in PostgreSQL (`sql/00_schema_and_load.sql`, `w4_load_and_reconcile.sql`).
- Built reporting views and analytical risk queries to monitor fraud rates, loss concentration, and flagged volume by behavioural segment.

### Week 3 — Statistical Testing & Triage (Excel 365)
- Validated threshold trade-offs and segment-level risk lift in `excel/Fraud_Statistical_Analysis.xlsx` using dynamic Excel 365 formulas (`LET`, `FILTER`, `SORT`, `TAKE`, `HSTACK`, `XLOOKUP`).
- Confirmed statistically significant separation between high-risk behavioural segments and baseline traffic.

### Week 4 — Power BI Executive Dashboard & Parity Validation
- **Dashboard:** `fraud_risk_dashboard.pbix` built on a verified star schema backed by PostgreSQL with **24 DAX measures** inside `_Measures`.
- **Report Pages:**
  - **Executive:** Dynamic `Fraud Threshold` slider, `Precision & Recall Trade-off` curve, KPI cards (`Total Transactions`, `Flagged Transactions`, `Prevented Fraud Loss`, `Missed Fraud Loss`, `Net Benefit`, `F1 Score`, `Flagged Change vs 0.50`), `Confusion Matrix Table`, and `Flagged Transactions` by segment.
  - **Behavioural Risk Segmentation:** Alert volume vs. fraud rate scatter plot (sized by total fraud loss), `Total Fraud Loss vs. Prevented Fraud Loss` bar chart, and `Segment Risk Summary` table.
  - **Transaction Details:** Row-level drill-through table (`txn_id`, `amount`, `risk_score`, `is_fraud`, `fraud_probability`, `segment_fraud_rate`) with Back navigation.
  - **QA Parity (hidden):** Kept hidden from executive viewing while preserving full audit parity proof inside the `.pbix`.
- **Model Parity:** **100% statistical parity** verified against Python benchmarks at `0.30`, `0.50`, and `0.70` thresholds (`w4_parity_thresholds.{csv,json,py}`).
- **Baseline Operating Point (`0.50` threshold):**
  - `283,726` transactions | `428` flagged (`391` TP, `37` FP, `82` FN, `283,216` TN)
  - `$43,983.36` prevented loss | `$14,608.03` missed loss | `$43.80K` net benefit | `0.87` F1 score
- **Threshold Recommendation:** Use **`0.50`** as the balanced default operating point (strong precision/recall trade-off and `$43.80K` net benefit). Lower to **`0.30`** only during elevated-risk windows where catching additional fraud (`+3` frauds, `+$11.85` prevented) justifies reviewing `+17` extra alerts.
- **Export Note:** Static PDF export is saved as `fraud_risk_dashboard_2.pdf` (Page 2's summary table slightly truncates in Power BI's PDF exporter; full interactive tables are available inside `.pbix`).
- **Walkthrough Video :** [Watch Walkthrough on Google Drive](https://drive.google.com/file/d/1BN2-UYWeQiTJiJubUGtUNFc3NyQk3Oih/view?usp=sharing)
