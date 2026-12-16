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
   Open `dashboard/Risk_Command_Dashboard.pbix`, refresh data, and verify the threshold slider against `threshold_curve.csv`.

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

*Weeks 2–4 findings and threshold recommendation will be added as those phases complete.*
