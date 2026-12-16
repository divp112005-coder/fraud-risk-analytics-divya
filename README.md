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
│   └── 01_data_preparation.ipynb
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
   Run `notebooks/01_data_preparation.ipynb` top-to-bottom, then `notebooks/02_risk_scoring.ipynb` (to be created).
4. **Week 2 (SQL):**
   Execute `sql/00_schema_and_load.sql` and the analytical queries in PostgreSQL.
5. **Week 3 (Excel):**
   Refresh `excel/Fraud_Statistical_Analysis.xlsx` from `data/processed/transactions_scored.csv` and `segment_profile.csv`.
6. **Week 4 (Power BI):**
   Open `dashboard/Risk_Command_Dashboard.pbix`, refresh data, and verify the threshold slider against `threshold_curve.csv`.

## Golden Numbers (Reconciliation Baseline)

*To be populated after running `02_risk_scoring.ipynb` (Cell 5):*

| Metric | Value |
| :--- | :--- |
| Transactions (clean) | *TBD* |
| Fraud count | *TBD* |
| Total fraud loss (EUR) | *TBD* |

## Key Findings & Recommendation

*To be updated as Weeks 1–4 are completed.*
