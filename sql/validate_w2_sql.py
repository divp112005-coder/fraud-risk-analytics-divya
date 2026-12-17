"""
validate_w2_sql.py | Week 2 Python Validation & Query Result Export
--------------------------------------------------------------------
1. Manually validates W2 D2 (3-hour rolling fraud rate on segment BRS-11).
2. Runs W2 D3 (dense 0..47 hourly grid + 24h trailing baseline spike detection).
3. Exports Week 2 query result CSVs to reports/exports/.
4. Verifies Golden Reconciliation (283,726 txns | 473 frauds | $58,591.39).
"""

from pathlib import Path
import numpy as np
import pandas as pd

OUT_DIR = Path("reports/exports")
OUT_DIR.mkdir(parents=True, exist_ok=True)

tx = pd.read_csv("data/processed/transactions_scored.csv")
sp = pd.read_csv("data/processed/segment_profile.csv")

# -----------------------------------------------------------------------------
# 0. Golden Reconciliation Check
# -----------------------------------------------------------------------------
total_txns = len(tx)
total_frauds = int(tx["is_fraud"].sum())
total_loss = round(float(tx.loc[tx["is_fraud"] == 1, "amount"].sum()), 2)
assert total_txns == 283726, f"Expected 283726, got {total_txns}"
assert total_frauds == 473, f"Expected 473, got {total_frauds}"
assert total_loss == 58591.39, f"Expected 58591.39, got {total_loss}"
print(f"[PASS] Reconciliation: {total_txns:,} txns | {total_frauds} frauds | ${total_loss:,.2f}")

# -----------------------------------------------------------------------------
# 1. W2 D2: 3-Hour Rolling Fraud Rate (Manual Python Validation on BRS-11)
# -----------------------------------------------------------------------------
seg_hr = (
    tx.groupby(["risk_segment", "hour_index"], as_index=False)
      .agg(
          txn_count=("txn_id", "size"),
          fraud_count=("is_fraud", "sum"),
          fraud_amount=("amount", lambda s: s[tx.loc[s.index, "is_fraud"] == 1].sum()),
      )
)

rolling_rows = []
for seg, grp in seg_hr.groupby("risk_segment"):
    grp = grp.sort_values("hour_index").reset_index(drop=True)
    for _, row in grp.iterrows():
        h = int(row["hour_index"])
        w = grp[(grp["hour_index"] >= h - 2) & (grp["hour_index"] <= h)]
        t3 = int(w["txn_count"].sum())
        f3 = int(w["fraud_count"].sum())
        l3 = round(float(w["fraud_amount"].sum()), 2)
        rolling_rows.append({
            "risk_segment": seg,
            "hour_index": h,
            "hour_of_day": h % 24,
            "txn_3h": t3,
            "fraud_3h": f3,
            "rolling_3h_fraud_rate_pct": round(f3 / t3 * 100, 4) if t3 else 0.0,
            "fraud_loss_3h": l3,
        })

rolling_df = pd.DataFrame(rolling_rows)
peaks = (
    rolling_df[rolling_df["txn_3h"] >= 100]
    .sort_values(["rolling_3h_fraud_rate_pct", "fraud_loss_3h"], ascending=[False, False])
    .groupby("risk_segment", as_index=False)
    .first()
    .sort_values("rolling_3h_fraud_rate_pct", ascending=False)
)
peaks.to_csv(OUT_DIR / "w2_rolling_3h_peaks.csv", index=False)

brs11_peak = peaks[peaks["risk_segment"] == "BRS-11"].iloc[0]
print(
    f"[W2 D2 Validation] BRS-11 peak 3h window: hour_index={int(brs11_peak['hour_index'])} "
    f"(hour_of_day={int(brs11_peak['hour_of_day'])}), txn_3h={int(brs11_peak['txn_3h'])}, "
    f"fraud_3h={int(brs11_peak['fraud_3h'])}, rate={brs11_peak['rolling_3h_fraud_rate_pct']}%, "
    f"loss=${brs11_peak['fraud_loss_3h']:,.2f}"
)

# -----------------------------------------------------------------------------
# 2. W2 D3: Dense Hourly Grid (0..47) & Volume Spike Detection (>= 4.0x)
# -----------------------------------------------------------------------------
segments = sorted(tx["risk_segment"].unique())
grid = pd.MultiIndex.from_product([segments, range(48)], names=["risk_segment", "hour_index"]).to_frame(index=False)
hv = grid.merge(
    tx.groupby(["risk_segment", "hour_index"], as_index=False)
      .agg(txn_count=("txn_id", "size"), fraud_count=("is_fraud", "sum")),
    on=["risk_segment", "hour_index"],
    how="left",
).fillna({"txn_count": 0, "fraud_count": 0})
hv["txn_count"] = hv["txn_count"].astype(int)
hv["fraud_count"] = hv["fraud_count"].astype(int)

hv = hv.sort_values(["risk_segment", "hour_index"]).reset_index(drop=True)
hv["baseline_avg"] = hv.groupby("risk_segment")["txn_count"].transform(
    lambda s: s.shift(1).rolling(24, min_periods=1).mean()
)
hv["history_hours"] = hv.groupby("risk_segment")["txn_count"].transform(
    lambda s: s.shift(1).rolling(24, min_periods=1).count()
)
hv["same_hour_prev_day"] = hv.groupby("risk_segment")["txn_count"].shift(24)
hv["spike_ratio"] = (hv["txn_count"] / hv["baseline_avg"].replace(0, np.nan)).round(2)
hv["pct_change"] = ((hv["txn_count"] - hv["baseline_avg"]) / hv["baseline_avg"].replace(0, np.nan) * 100).round(1)

spikes = hv[
    (hv["history_hours"] >= 12)
    & (hv["txn_count"] >= 20)
    & (hv["spike_ratio"] >= 4.0)
].merge(sp[["risk_segment", "risk_tier"]], on="risk_segment", how="left")

spikes["hour_of_day"] = spikes["hour_index"] % 24
spikes["spike_type"] = np.where(
    spikes["same_hour_prev_day"].notna() & (spikes["txn_count"] >= 4.0 * spikes["same_hour_prev_day"]),
    "Spike vs baseline AND vs same hour yesterday",
    "Spike vs baseline only",
)
spikes = spikes[
    ["risk_segment", "hour_index", "hour_of_day", "txn_count", "baseline_avg",
     "spike_ratio", "pct_change", "same_hour_prev_day", "fraud_count", "risk_tier", "spike_type"]
].sort_values(["spike_ratio", "txn_count"], ascending=[False, False])
spikes["baseline_avg"] = spikes["baseline_avg"].round(1)
spikes.to_csv(OUT_DIR / "w2_volume_spikes.csv", index=False)
print(f"[W2 D3 Spikes] {len(spikes)} volume spikes detected (>= 4.0x trailing 24h baseline)")
if len(spikes):
    print(spikes.head(5).to_string(index=False))

# -----------------------------------------------------------------------------
# 3. W2 D4 & D5: Segment Summary, Hourly Z-Test, and Alert Queue Exports
# -----------------------------------------------------------------------------
seg_sum = sp.sort_values("fraud_loss", ascending=False).copy()
seg_sum["loss_share_pct"] = (seg_sum["fraud_loss"] / total_loss * 100).round(2)
seg_sum["cum_loss_share_pct"] = seg_sum["loss_share_pct"].cumsum().round(2)
seg_sum.to_csv(OUT_DIR / "w2_segment_summary.csv", index=False)

p0 = tx["is_fraud"].mean()
hr = (
    tx.groupby("hour_of_day", as_index=False)
      .agg(
          transactions=("txn_id", "size"),
          frauds=("is_fraud", "sum"),
          fraud_loss=("amount", lambda s: round(float(s[tx.loc[s.index, "is_fraud"] == 1].sum()), 2)),
          avg_model_probability=("fraud_probability", "mean"),
      )
)
hr["p_hat"] = hr["frauds"] / hr["transactions"]
hr["fraud_rate_pct"] = (hr["p_hat"] * 100).round(4)
hr["z_score"] = ((hr["p_hat"] - p0) / np.sqrt(p0 * (1 - p0) / hr["transactions"])).round(2)
hr["significance"] = np.select(
    [hr["z_score"] > 3.08, hr["z_score"] > 1.96, hr["z_score"] < -1.96],
    ["Elevated (Bonferroni)", "Elevated (95%)", "Below normal"],
    default="Within normal range",
)
hr.to_csv(OUT_DIR / "w2_hourly_ztest.csv", index=False)

q = tx[tx["risk_score"] >= 50.0].merge(sp[["risk_segment", "risk_tier"]], on="risk_segment")
q["priority"] = np.select(
    [(q["risk_score"] >= 80) & (q["risk_tier"] == "High"), q["risk_score"] >= 60],
    ["P1 - Review now", "P2 - Review today"],
    default="P3 - Queue",
)
q_sum = (
    q.groupby("priority", as_index=False)
     .agg(
         alert_count=("txn_id", "size"),
         actual_frauds=("is_fraud", "sum"),
         fraud_loss_captured=("amount", lambda s: round(float(s[q.loc[s.index, "is_fraud"] == 1].sum()), 2)),
     )
)
q_sum["false_positives"] = q_sum["alert_count"] - q_sum["actual_frauds"]
q_sum["precision_pct"] = (q_sum["actual_frauds"] / q_sum["alert_count"] * 100).round(2)
q_sum.to_csv(OUT_DIR / "w2_alert_queue_summary.csv", index=False)

print(f"[W2 D5 Exports] Saved 5 CSVs to {OUT_DIR}/")
