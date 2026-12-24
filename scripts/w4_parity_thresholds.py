"""
w4_parity_thresholds.py | Week 4 Power BI DAX Parity Reference
---------------------------------------------------------------
Computes exact threshold metrics at risk_score >= 30, 50, and 70
(fraud_probability >= 0.30, 0.50, 0.70) from data/processed/transactions_scored.csv,
verifies parity with data/processed/threshold_curve.csv, and writes:
  - reports/exports/w4_parity_thresholds.csv
  - reports/exports/w4_parity_thresholds.json
"""

import json
from pathlib import Path
import pandas as pd

OUT_DIR = Path("reports/exports")
OUT_DIR.mkdir(parents=True, exist_ok=True)

tx = pd.read_csv("data/processed/transactions_scored.csv")
tc = pd.read_csv("data/processed/threshold_curve.csv")

total_txns = len(tx)
total_frauds = int(tx["is_fraud"].sum())
total_loss = round(float(tx.loc[tx["is_fraud"] == 1, "amount"].sum()), 2)

assert total_txns == 283726, f"Expected 283726 rows, got {total_txns}"
assert total_frauds == 473, f"Expected 473 frauds, got {total_frauds}"
assert total_loss == 58591.39, f"Expected 58591.39 loss, got {total_loss}"

is_fraud = tx["is_fraud"] == 1
flagged_50 = int((tx["fraud_probability"] >= 0.50).sum())
review_cost_per_alert = 5.0

rows = []
for score_thr in (30, 50, 70):
    prob_thr = round(score_thr / 100.0, 2)
    flag = tx["fraud_probability"] >= prob_thr

    tp = int((flag & is_fraud).sum())
    fp = int((flag & ~is_fraud).sum())
    fn = int((~flag & is_fraud).sum())
    tn = int((~flag & ~is_fraud).sum())
    flagged = tp + fp

    precision = round(tp / flagged, 6) if flagged else 0.0
    recall = round(tp / (tp + fn), 6)
    fpr = round(fp / (fp + tn), 8)
    f1 = round(2 * precision * recall / (precision + recall), 6) if (precision + recall) else 0.0

    prevented_loss = round(float(tx.loc[flag & is_fraud, "amount"].sum()), 2)
    missed_loss = round(total_loss - prevented_loss, 2)
    loss_capture_rate = round(prevented_loss / total_loss, 6)
    alerts_per_1k = round(flagged / total_txns * 1000, 4)
    net_benefit = round(prevented_loss - (fp * review_cost_per_alert), 2)

    # Verify exact parity with threshold_curve.csv
    ref = tc[tc["threshold"] == prob_thr].iloc[0]
    assert flagged == int(ref["flagged"]), f"Flagged mismatch at {prob_thr}"
    assert tp == int(ref["tp"]) and fp == int(ref["fp"]), f"TP/FP mismatch at {prob_thr}"
    assert prevented_loss == round(float(ref["prevented_loss"]), 2), f"Loss mismatch at {prob_thr}"

    rows.append({
        "risk_score_threshold": score_thr,
        "prob_threshold": prob_thr,
        "flagged_transactions": flagged,
        "flagged_change_vs_050": flagged - flagged_50,
        "tp": tp,
        "fp": fp,
        "fn": fn,
        "tn": tn,
        "precision": precision,
        "recall": recall,
        "fpr": fpr,
        "f1_score": f1,
        "prevented_fraud_loss": prevented_loss,
        "missed_fraud_loss": missed_loss,
        "loss_capture_rate": loss_capture_rate,
        "alerts_per_1k_txns": alerts_per_1k,
        "net_benefit_at_5": net_benefit,
    })

out_df = pd.DataFrame(rows)
csv_path = OUT_DIR / "w4_parity_thresholds.csv"
json_path = OUT_DIR / "w4_parity_thresholds.json"

out_df.to_csv(csv_path, index=False)
payload = {
    "reconciliation_baseline": {
        "total_transactions": total_txns,
        "actual_fraud_count": total_frauds,
        "total_fraud_loss": total_loss,
        "review_cost_per_alert": review_cost_per_alert,
    },
    "thresholds": rows,
}
json_path.write_text(json.dumps(payload, indent=2), encoding="utf-8")

print(f"[PASS] Parity verified against threshold_curve.csv | Saved {csv_path} & {json_path}")
print(out_df[[
    "risk_score_threshold", "prob_threshold", "flagged_transactions",
    "flagged_change_vs_050", "tp", "fp", "precision", "recall", "fpr",
    "prevented_fraud_loss", "missed_fraud_loss", "net_benefit_at_5"
]].to_string(index=False))
