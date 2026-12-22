# Week 3 Statistical Findings & Risk Review Engine

**Workbook:** `excel/Fraud_Statistical_Analysis.xlsx`  
**Golden Reconciliation Totals:** `283,726` transactions | `473` fraud cases (`0.1667%`) | `58,591.39` total fraud loss (currency units)

---

## 1. Executive Summary (Plain-English Overview)

Our statistical tests confirm two practical insights for Fraud Operations. First, fraud is heavily concentrated in four High-tier behavioural segments (`BRS-03`, `BRS-11`, `BRS-13`, and `BRS-17`): while they account for roughly 10.4% of all transactions (`29,459` of `283,726`), they generate `295` of the `473` fraud cases—a **1.00% fraud rate versus 0.07%** across the rest of the portfolio. That gap is overwhelmingly real rather than random noise. Second, fraudulent transactions average **35.46 currency units higher** than legitimate ones (`123.87` vs. `88.41`), which is statistically significant at the 5% level—but the *typical* (median) fraudulent charge is actually much **smaller** than a legitimate charge (`9.82` vs. `22.00`). Because fraud includes both many tiny card-testing charges and occasional large payouts, we should not rely on a single dollar cut-off rule; the dynamic **Top 50 Risk Review Engine** paired with model risk scores is far more effective, catching over **82% of fraud cases** and **75% of fraud losses** at a threshold of `50` with very few false alarms.

---

## 2. Two-Tailed Two-Sample Z-Test: Fraud vs. Legitimate Transaction Amount

* **H₀:** Mean transaction amount of fraudulent charges equals legitimate charges ($\mu_{\text{fraud}} = \mu_{\text{legit}}$).
* **H₁:** Mean transaction amounts differ ($\mu_{\text{fraud}} \neq \mu_{\text{legit}}$).
* **Method:** Unpooled (Welch-style) two-sample Z-test, $\alpha = 0.05$.

| Metric | Fraud (`is_fraud = 1`) | Legitimate (`is_fraud = 0`) |
| :--- | ---: | ---: |
| Sample size ($n$) | 473 | 283,253 |
| Mean amount | 123.87 | 88.41 |
| Standard deviation (`STDEV.S`) | 260.21 | 250.38 |
| Median amount | 9.82 | 22.00 |

| Test Statistic / Result | Value |
| :--- | ---: |
| Significance level ($\alpha$) | 0.05 |
| Difference in means (Fraud − Legit) | +35.46 |
| Standard error (Welch, unpooled) | 11.97 |
| Z-statistic | 2.96 |
| Z-critical (two-tailed) | ±1.96 |
| Two-tailed *p*-value | 0.0031 |
| 95% Confidence Interval (mean diff) | [11.99, 58.93] |
| Effect size (Cohen's *d*, pooled SD) | 0.14 (negligible) |
| **Decision** | **Reject H₀ (Significant)** |

### Mean vs. Median Interpretation (Distribution Skew)

Although the Z-test rejects H₀ ($Z = 2.96$, $p = 0.0031$), **statistical significance does not equal a simple rule threshold**:

* **Opposite directions:** Fraud has a *higher mean* (`123.87` vs. `88.41`) but a *much lower median* (`9.82` vs. `22.00`).
* **Why this happens:** Both groups are heavily right-skewed. A handful of high-value fraudulent transactions pull the fraud mean sharply upward, while more than half of all fraud cases are small charges under `9.82` (consistent with card-testing behaviour).
* **Rule-design takeaway:** Setting a naive "flag only large amounts" rule would miss the majority of fraud cases. Risk scoring should combine behavioural features (`V1`–`V28` / segment tier) and **amount bands**, not a single dollar cut-off. Additionally, Cohen's *d* = `0.14` indicates a negligible practical effect size despite the large sample making the *p*-value small.

---

## 3. Two-Proportion Z-Test: High-Tier Segments vs. Rest of Dataset

* **High-Tier Definition:** Segments with `risk_lift >= 3.0` (`BRS-03`, `BRS-11`, `BRS-13`, `BRS-17`).
* **H₀:** High-tier fraud rate equals the fraud rate of the rest of the dataset ($p_1 = p_2$).
* **H₁:** Fraud rates differ ($p_1 \neq p_2$).

| Metric | High-Tier | Rest of Data |
| :--- | ---: | ---: |
| Sample size ($n$) | 29,459 | 254,267 |
| Fraud cases ($x$) | 295 | 178 |
| Fraud rate ($p$) | 1.0014% | 0.0700% |

| Test Statistic / Result | Value |
| :--- | ---: |
| Pooled proportion | 0.1667% |
| Standard error (pooled) | 0.000251 |
| Z-statistic | 37.10 |
| Two-tailed *p*-value | < 0.0001 |
| Rate difference ($p_1 - p_2$) | +0.9314% |
| 95% CI for difference (unpooled) | [+0.8172%, +1.0455%] |
| **Decision** | **Reject H₀ (Significant)** |

---

## 4. Top 50 Risk Review Engine: Alert Panel at Thresholds 30, 50 & 70

From the `Top50` Alert Panel (`L2:M8`), adjusting the minimum risk score (`$B$2`) demonstrates the trade-off between fraud capture (recall) and analyst workload (false positives):

| Risk Score Threshold | Flagged Txns | Fraud Caught (TP) | False Positives (FP) | Precision | Recall | Fraud Loss Caught | Fraud Loss Missed |
| :---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **30** | 445 | 394 | 51 | 88.54% | 83.30% | 43,995.21 | 14,596.18 |
| **50** | 428 | 391 | 37 | 91.36% | 82.66% | 43,983.36 | 14,608.03 |
| **70** | 415 | 385 | 30 | 92.77% | 81.40% | 42,701.30 | 15,890.09 |

### Key Trade-Off Observation
* Moving from **50 → 30** adds `17` alerts (`14` false positives, only `3` extra fraud cases) for just **`11.85`** in additional prevented loss—diminishing returns.
* Moving from **50 → 70** saves `13` alerts (`7` fewer false positives) but misses `6` fraud cases and **`1,282.06`** in additional fraud loss.
* On a pure loss-versus-alert-cost basis, **threshold 50** provides the strongest operating balance heading into Week 4's interactive BI dashboard.

---

## 5. Evidence Checklist (`reports/screenshots/`)

* `w3_ztest_formulas_proportion.png` — `Z_Test` formula view (Proportion Z-test block)
* `w3_ztest_formulas_amount.png` — `Z_Test` formula view (Amount Z-test block)
* `w3_top50_default_50_all.png` — Default (`B2 = 50`, `B3 = All`, `B4 = 50`)
* `w3_top50_strict_99.png` — Strict threshold (`B2 = 99`, `B3 = All`, `B4 = 50`)
* `w3_top50_segment_high.png` — Single High-tier segment (`B2 = 50`, `B3 = BRS-11`, `B4 = 50`)
* `w3_top50_empty_100.png` — Empty result (`B2 = 100`, `B3 = BRS-04`, clean fallback message)
