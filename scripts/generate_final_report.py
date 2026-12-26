"""
generate_final_report.py | Build Executive Capstone PDF (reports/final_report.pdf)
"""

from pathlib import Path
import textwrap
import pandas as pd
import matplotlib.pyplot as plt
import matplotlib.patches as patches
from matplotlib.backends.backend_pdf import PdfPages
from PIL import Image

OUT_PDF = Path("reports/final_report.pdf")
OUT_PDF.parent.mkdir(parents=True, exist_ok=True)

# Palette: Navy / Slate / Teal / Gold
NAVY = "#0F2744"
SLATE = "#334E68"
MUTED = "#627D98"
TEAL = "#0D9488"
GOLD = "#D97706"
BG_LIGHT = "#F4F7FA"
BORDER = "#CBD5E1"
WHITE = "#FFFFFF"

tc = pd.read_csv("data/processed/threshold_curve.csv")
sp = pd.read_csv("data/processed/segment_profile.csv")
parity = pd.read_csv("reports/exports/w4_parity_thresholds.csv")


def new_page(figsize=(8.5, 11)):
    fig = plt.figure(figsize=figsize, facecolor=WHITE)
    ax = fig.add_axes([0, 0, 1, 1])
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.axis("off")
    return fig, ax


def add_header_footer(ax, section_label, page_num, total_pages=8):
    # Top accent bar
    ax.add_patch(patches.Rectangle((0, 0.965), 1, 0.035, facecolor=NAVY, edgecolor="none"))
    ax.text(0.06, 0.982, "VISA PAYMENTS RISK & FRAUD OPERATIONS  |  CAPSTONE REPORT",
            color=WHITE, fontsize=8.5, fontweight="bold", va="center")
    ax.text(0.94, 0.982, section_label, color="#99F6E4", fontsize=8.5,
            fontweight="bold", va="center", ha="right")
    # Footer
    ax.plot([0.06, 0.94], [0.048, 0.048], color=BORDER, linewidth=0.8)
    ax.text(0.06, 0.032, "Predictive Fraud Analytics & Behavioural Risk Segmentation",
            color=MUTED, fontsize=8, va="center")
    ax.text(0.94, 0.032, f"Page {page_num} of {total_pages}",
            color=SLATE, fontsize=8, fontweight="bold", va="center", ha="right")


def add_section_title(ax, y, title, subtitle=None):
    ax.add_patch(patches.Rectangle((0.06, y - 0.006), 0.008, 0.032, facecolor=TEAL, edgecolor="none"))
    ax.text(0.078, y + 0.012, title, color=NAVY, fontsize=15, fontweight="bold", va="center")
    if subtitle:
        ax.text(0.078, y - 0.012, subtitle, color=MUTED, fontsize=9.5, va="center")


def add_wrapped_text(ax, x, y, text, width=92, fontsize=9.5, color=SLATE, line_spacing=0.020):
    lines = []
    for para in text.split("\n"):
        if para.strip() == "":
            lines.append("")
        else:
            lines.extend(textwrap.wrap(para, width=width))
    cur_y = y
    for line in lines:
        if line:
            ax.text(x, cur_y, line, color=color, fontsize=fontsize, va="top")
        cur_y -= line_spacing
    return cur_y


def draw_table(ax, bbox, col_labels, rows, col_widths=None, header_color=NAVY, font_size=8.2):
    x0, y0, w, h = bbox
    n_rows = len(rows) + 1
    row_h = h / n_rows
    if col_widths is None:
        col_widths = [w / len(col_labels)] * len(col_labels)
    else:
        s = sum(col_widths)
        col_widths = [cw / s * w for cw in col_widths]

    # Header
    cx = x0
    for j, lbl in enumerate(col_labels):
        ax.add_patch(patches.Rectangle((cx, y0 + h - row_h), col_widths[j], row_h,
                                       facecolor=header_color, edgecolor=WHITE, linewidth=0.6))
        ax.text(cx + col_widths[j] / 2, y0 + h - row_h / 2, lbl,
                color=WHITE, fontsize=font_size, fontweight="bold", ha="center", va="center")
        cx += col_widths[j]

    # Body
    for i, r in enumerate(rows):
        ry = y0 + h - (i + 2) * row_h
        bg = BG_LIGHT if i % 2 == 1 else WHITE
        cx = x0
        for j, val in enumerate(r):
            ax.add_patch(patches.Rectangle((cx, ry), col_widths[j], row_h,
                                           facecolor=bg, edgecolor=BORDER, linewidth=0.5))
            ax.text(cx + col_widths[j] / 2, ry + row_h / 2, str(val),
                    color=SLATE, fontsize=font_size, ha="center", va="center")
            cx += col_widths[j]


with PdfPages(OUT_PDF) as pdf:
    # =========================================================================
    # PAGE 1: Title Page & Executive Summary
    # =========================================================================
    fig, ax = new_page()
    # Hero banner
    ax.add_patch(patches.Rectangle((0, 0.72), 1, 0.28, facecolor=NAVY, edgecolor="none"))
    ax.add_patch(patches.Rectangle((0, 0.712), 1, 0.008, facecolor=TEAL, edgecolor="none"))
    ax.text(0.06, 0.92, "VISA PAYMENTS RISK & FRAUD OPERATIONS  |  CAPSTONE REPORT",
            color="#99F6E4", fontsize=9.5, fontweight="bold")
    ax.text(0.06, 0.84, "Predictive Fraud Analytics &\nBehavioural Risk Segmentation",
            color=WHITE, fontsize=24, fontweight="bold", va="center")
    ax.text(0.06, 0.75, "End-to-End Risk Scoring, Relational Monitoring, Statistical Triage & Executive BI",
            color="#CBD5E1", fontsize=11)

    # Golden Reconciliation KPI Cards
    kpis = [
        ("CLEAN TRANSACTIONS", "283,726", "Deduplicated from 284,807"),
        ("ACTUAL FRAUD CASES", "473", "0.1667% portfolio rate"),
        ("TOTAL FRAUD LOSS", "$58,591.39", "100% reconciled across tools"),
        ("DEFAULT THRESHOLD", "0.50", "$43,983.36 prevented | 0.87 F1"),
    ]
    card_w, gap = 0.205, 0.02
    for idx, (lbl, val, sub) in enumerate(kpis):
        cx = 0.06 + idx * (card_w + gap)
        ax.add_patch(patches.Rectangle((cx, 0.56), card_w, 0.115, facecolor=BG_LIGHT,
                                       edgecolor=BORDER, linewidth=1))
        ax.add_patch(patches.Rectangle((cx, 0.668), card_w, 0.007,
                                       facecolor=GOLD if idx == 3 else TEAL, edgecolor="none"))
        ax.text(cx + 0.012, 0.648, lbl, color=MUTED, fontsize=7.5, fontweight="bold")
        ax.text(cx + 0.012, 0.608, val, color=NAVY, fontsize=16, fontweight="bold")
        ax.text(cx + 0.012, 0.575, sub, color=SLATE, fontsize=7.5)

    add_section_title(ax, 0.505, "Executive Summary",
                      "Project objective, business impact & headline recommendation")
    exec_text = (
        "Objective: Build a leak-free, end-to-end fraud analytics product that scores every card transaction, "
        "profiles behavioural risk segments, validates patterns with formal statistics, and gives Fraud "
        "Operations an interactive threshold control.\n\n"
        "Business Impact: Using 5-fold stratified cross-validation with HistGradientBoostingClassifier "
        "(PR-AUC 0.8477, ROC-AUC 0.9852), the system isolates 428 high-risk alerts at the 0.50 threshold—"
        "catching 391 of 473 frauds (82.66% recall) at 91.36% precision (only 37 false positives) and "
        "preventing $43,983.36 in fraud loss ($43,798.36 net benefit at $5/alert).\n\n"
        "Headline Recommendation: Deploy 0.50 as the balanced default operating threshold. Reserve 0.30 "
        "for elevated-risk windows where catching +3 additional frauds (+$11.85 prevented) justifies "
        "reviewing +17 extra alerts."
    )
    add_wrapped_text(ax, 0.06, 0.465, exec_text, width=96, fontsize=9.8, line_spacing=0.022)

    # Footer on Page 1
    ax.plot([0.06, 0.94], [0.048, 0.048], color=BORDER, linewidth=0.8)
    ax.text(0.06, 0.032, "Predictive Fraud Analytics & Behavioural Risk Segmentation", color=MUTED, fontsize=8, va="center")
    ax.text(0.94, 0.032, "Page 1 of 8", color=SLATE, fontsize=8, fontweight="bold", va="center", ha="right")
    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 2: Method Overview
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "METHOD OVERVIEW", 2)
    add_section_title(ax, 0.90, "End-to-End Solution Architecture",
                      "Four connected layers with strict golden-number reconciliation")

    arch_text = (
        "Data flows left-to-right across four weekly layers. Every downstream layer—PostgreSQL, Excel 365, "
        "and Power BI—reconciles exactly to Python's golden baseline: 283,726 clean transactions, "
        "473 fraud cases (0.1667%), and $58,591.39 total fraud loss."
    )
    add_wrapped_text(ax, 0.06, 0.85, arch_text, width=96, fontsize=9.5)

    arch_rows = [
        ["Week 1", "Python Prep &\nRisk Scoring", "De-duplication, time features, 20 K-Means\nsegments (BRS-01..20), RobustScaler +\nSMOTE inside 5-fold CV", "transactions_scored.csv\nsegment_profile.csv\nthreshold_curve.csv"],
        ["Week 2", "PostgreSQL 16\nRisk Layer", "Idempotent schema, \\copy load, 3h rolling\nrates, 24h dense-grid spike detection,\nhourly Z-tests & 4 reporting views", "sql/00..04_*.sql\nw4_load_and_reconcile.sql\nreports/exports/*.csv"],
        ["Week 3", "Excel 365\nStatistical Triage", "Welch two-sample Z-test, two-proportion\nZ-test, dynamic Top 50 engine (LET,\nFILTER, SORT, TAKE, HSTACK, XLOOKUP)", "Fraud_Statistical_\nAnalysis.xlsx\nweek3_statistical_findings.md"],
        ["Week 4", "Power BI\nCommand BI", "Star schema (fraud_txn, DimSegment,\nDimHour), 24 DAX measures in _Measures,\nWhat-If slider & Python parity checks", "fraud_risk_dashboard.pbix\ndax/w4_measures.dax\nw4_parity_thresholds.csv"],
    ]
    draw_table(ax, (0.06, 0.34, 0.88, 0.43),
               ["Phase", "Component", "Core Methodology", "Key Artifacts"],
               arch_rows, col_widths=[0.11, 0.18, 0.43, 0.28], font_size=8.3)

    add_section_title(ax, 0.27, "Leakage-Free Modelling Safeguards",
                      "Preventing data leakage in rare-event fraud detection")
    safeguard_text = (
        "1. Split & Fold Isolation: RobustScaler (Amount, Time) and SMOTE (sampling_strategy=0.10) live "
        "inside imblearn.pipeline.Pipeline, so scaling and synthetic oversampling are fitted strictly on "
        "training folds during 5-fold stratified cross-validation.\n"
        "2. Unsupervised Segmentation: MiniBatchKMeans (20 clusters) is fitted on V1–V28 without Class.\n"
        "3. Metric Discipline: Models are ranked by PR-AUC rather than accuracy (>99.8% even for a naive model)."
    )
    add_wrapped_text(ax, 0.06, 0.22, safeguard_text, width=96, fontsize=9.3, line_spacing=0.021)
    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 3: Key Findings — Week 1 (Python) & Week 2 (SQL)
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "FINDINGS: WEEK 1 & WEEK 2", 3)
    add_section_title(ax, 0.90, "Week 1: Python Modelling & Behavioural Segments",
                      "5-fold stratified CV comparison and segment-level risk lift")

    model_rows = [
        ["HistGradientBoostingClassifier (Winner)", "0.8477", "0.9852", "+0.1093 PR-AUC lift"],
        ["LogisticRegression (Baseline)", "0.7384", "0.9779", "Linear benchmark"],
    ]
    draw_table(ax, (0.06, 0.74, 0.88, 0.11),
               ["Candidate Model", "PR-AUC (Primary)", "ROC-AUC", "Notes"],
               model_rows, col_widths=[0.40, 0.18, 0.16, 0.26], font_size=8.5)

    seg_rows = [
        ["BRS-11", "High", "2,266", "69", "3.0450%", "18.27x", "$6,240.29"],
        ["BRS-17", "High", "1,575", "23", "1.4603%", "8.76x", "$463.05"],
        ["BRS-03", "High", "7,035", "101", "1.4357%", "8.61x", "$11,788.58"],
        ["BRS-13", "High", "18,583", "102", "0.5489%", "3.29x", "$5,493.40"],
        ["BRS-16", "Medium", "2,829", "10", "0.3535%", "2.12x", "$12,503.58"],
    ]
    draw_table(ax, (0.06, 0.48, 0.88, 0.22),
               ["Segment", "Tier", "Txns", "Frauds", "Fraud Rate", "Risk Lift", "Fraud Loss"],
               seg_rows, col_widths=[0.13, 0.11, 0.13, 0.11, 0.16, 0.14, 0.22], font_size=8.3)

    add_section_title(ax, 0.41, "Week 2: PostgreSQL Relational Risk Monitoring",
                      "Reconciliation, rolling 3-hour windows, volume spikes & peak hours")
    w2_text = (
        "• Golden Reconciliation: PostgreSQL tables (transactions_scored, segment_profile, threshold_curve) "
        "reconcile 100% to 283,726 transactions, 473 frauds, and $58,591.39 total fraud loss.\n"
        "• Rolling 3-Hour Window: BRS-11 peaks at hour_index=7 (128 txns, 33 frauds, 25.7812% rolling rate).\n"
        "• Volume Spikes (Dense Grid 0..47): 24 spikes >= 4.0x trailing 24h baseline detected; largest in "
        "BRS-01 at hour_index=24 (1,121 txns vs 71.7 baseline, 15.64x).\n"
        "• Peak Fraud Hours (Bonferroni z > 3.08): Hours 2 (z=18.11), 4 (z=10.09), 11 (z=4.74, $6,570.73 "
        "loss), 3 (z=4.64), and 7 (z=3.15) are statistically elevated relative to capture start."
    )
    add_wrapped_text(ax, 0.06, 0.365, w2_text, width=96, fontsize=9.2, line_spacing=0.021)
    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 4: Key Findings — Week 3 (Excel 365) & Week 4 (Power BI)
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "FINDINGS: WEEK 3 & WEEK 4", 4)
    add_section_title(ax, 0.90, "Week 3: Excel 365 Statistical Testing & Triage",
                      "Formal hypothesis tests and dynamic Top 50 review engine")

    w3_text = (
        "• Amount Z-Test (Welch): Fraudulent charges average $123.87 vs $88.41 legitimate (+$35.46, Z=2.96, "
        "p=0.0031, 95% CI [11.99, 58.93]). However, the fraud median ($9.82) is lower than legitimate ($22.00) "
        "due to heavy right skew—proving a single dollar cut-off would miss small card-testing charges.\n"
        "• Segment Proportion Z-Test: High-tier segments (BRS-03, BRS-11, BRS-13, BRS-17) carry a 1.0014% "
        "fraud rate (295/29,459) vs 0.0700% elsewhere (178/254,267)—a statistically real gap.\n"
        "• Dynamic Top 50 Engine: Built with LET, FILTER, SORT, TAKE, HSTACK, and XLOOKUP; all 4 edge-case "
        "tests (default 50, strict 99, single segment, empty 100) passed without errors."
    )
    add_wrapped_text(ax, 0.06, 0.85, w3_text, width=96, fontsize=9.2, line_spacing=0.020)

    add_section_title(ax, 0.59, "Week 4: Power BI Executive Dashboard & DAX Parity",
                      "Star schema, 24 DAX measures & 100% Python parity")
    w4_text = (
        "• Star Schema & Measures: fraud_risk_dashboard.pbix connects fraud_txn (*:1) to DimSegment and "
        "DimHour, with 24 DAX measures in _Measures driven by the Fraud Threshold What-If slider.\n"
        "• Report Pages: (1) Executive (slider, trade-off curve, KPI cards, Confusion Matrix, segment alerts), "
        "(2) Behavioural Risk Segmentation (scatter plot, loss bar chart, segment summary), (3) Transaction "
        "Details (row-level drill-through with Back navigation), and (4) QA Parity (hidden audit page).\n"
        "• 100% Parity Verified: Every KPI card matches w4_parity_thresholds.csv at 0.30, 0.50, and 0.70."
    )
    add_wrapped_text(ax, 0.06, 0.54, w4_text, width=96, fontsize=9.2, line_spacing=0.020)

    parity_rows = [
        ["0.30", "445 (+17)", "394", "51", "88.54%", "83.30%", "$43,995.21", "$43,740.21"],
        ["0.50", "428 (0)", "391", "37", "91.36%", "82.66%", "$43,983.36", "$43,798.36"],
        ["0.70", "415 (-13)", "385", "30", "92.77%", "81.40%", "$42,701.30", "$42,551.30"],
    ]
    draw_table(ax, (0.06, 0.19, 0.88, 0.16),
               ["Threshold", "Flagged", "TP", "FP", "Precision", "Recall", "Prevented", "Net Benefit"],
               parity_rows, col_widths=[0.11, 0.13, 0.08, 0.08, 0.13, 0.12, 0.17, 0.18], font_size=8.3)
    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 5: Visual Evidence (Segment Chart + Excel Screenshots)
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "VISUAL EVIDENCE", 5)
    add_section_title(ax, 0.90, "Segment Loss Concentration & Excel Evidence",
                      "Top segments by fraud loss and Week 3 dynamic engine screenshots")

    # Embedded matplotlib bar chart of top 8 segments by fraud loss
    ax_chart = fig.add_axes([0.08, 0.55, 0.84, 0.28])
    top8 = sp.sort_values("fraud_loss", ascending=True).tail(8)
    colors = [GOLD if t == "High" else TEAL if t == "Medium" else MUTED for t in top8["risk_tier"]]
    ax_chart.barh(top8["risk_segment"], top8["fraud_loss"], color=colors)
    ax_chart.set_title("Top 8 Behavioural Risk Segments by Total Fraud Loss ($)", fontsize=10.5, fontweight="bold", color=NAVY)
    ax_chart.set_xlabel("Fraud Loss ($)", fontsize=9, color=SLATE)
    ax_chart.tick_params(labelsize=8.5)
    ax_chart.spines["top"].set_visible(False)
    ax_chart.spines["right"].set_visible(False)

    # Embed 2 Week 3 screenshots
    img1_path = Path("reports/screenshots/w3_top50_default_50_all.png")
    img2_path = Path("reports/screenshots/w3_ztest_formulas_amount.png")
    if img1_path.exists():
        ax_i1 = fig.add_axes([0.06, 0.12, 0.42, 0.34])
        ax_i1.imshow(Image.open(img1_path))
        ax_i1.axis("off")
        ax_i1.set_title("Excel Top 50 Engine (Threshold = 50)", fontsize=8.5, color=NAVY, fontweight="bold")
    if img2_path.exists():
        ax_i2 = fig.add_axes([0.52, 0.12, 0.42, 0.34])
        ax_i2.imshow(Image.open(img2_path))
        ax_i2.axis("off")
        ax_i2.set_title("Excel Welch Z-Test Formulas", fontsize=8.5, color=NAVY, fontweight="bold")

    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 6: Recommended Threshold & Trade-Off Analysis
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "THRESHOLD ANALYSIS", 6)
    add_section_title(ax, 0.90, "Recommended Threshold & Trade-Off Analysis",
                      "Comparing 0.30, 0.50 (Default), and 0.70 operating points")

    # Trade-off curve chart from threshold_curve.csv
    ax_tc = fig.add_axes([0.09, 0.54, 0.82, 0.28])
    sub_tc = tc[(tc["threshold"] >= 0.05) & (tc["threshold"] <= 0.95)]
    ax_tc.plot(sub_tc["threshold"], sub_tc["precision"] * 100, color=TEAL, linewidth=2, label="Precision (%)")
    ax_tc.plot(sub_tc["threshold"], sub_tc["recall"] * 100, color=NAVY, linewidth=2, label="Recall (%)")
    ax_tc.axvline(0.50, color=GOLD, linestyle="--", linewidth=1.8, label="Recommended Default (0.50)")
    ax_tc.axvline(0.30, color=MUTED, linestyle=":", linewidth=1.5, label="Elevated-Risk (0.30)")
    ax_tc.set_title("Precision vs. Recall Across Operating Thresholds", fontsize=10.5, fontweight="bold", color=NAVY)
    ax_tc.set_xlabel("Fraud Probability Threshold", fontsize=9, color=SLATE)
    ax_tc.set_ylabel("Percentage (%)", fontsize=9, color=SLATE)
    ax_tc.legend(fontsize=8, loc="lower left")
    ax_tc.spines["top"].set_visible(False)
    ax_tc.spines["right"].set_visible(False)

    full_rows = [
        ["0.30", "445", "394 / 51", "79 / 283,202", "88.54%", "83.30%", "0.8584", "$43,995.21", "$14,596.18", "$43,740.21"],
        ["0.50", "428", "391 / 37", "82 / 283,216", "91.36%", "82.66%", "0.8679", "$43,983.36", "$14,608.03", "$43,798.36"],
        ["0.70", "415", "385 / 30", "88 / 283,223", "92.77%", "81.40%", "0.8671", "$42,701.30", "$15,890.09", "$42,551.30"],
    ]
    draw_table(ax, (0.04, 0.30, 0.92, 0.17),
               ["Thr", "Flagged", "TP / FP", "FN / TN", "Prec", "Recall", "F1", "Prevented", "Missed", "Net Benefit"],
               full_rows, col_widths=[0.06, 0.08, 0.10, 0.14, 0.09, 0.09, 0.08, 0.12, 0.12, 0.12], font_size=7.6)

    rec_text = (
        "Why 0.50 is the Balanced Default: At 0.50, Fraud Operations reviews 428 alerts (1.51 per 1,000 txns) "
        "and captures $43,983.36 in fraud loss at 91.36% precision, achieving the highest Net Benefit ($43,798.36) "
        "and F1 score (0.8679) among the three benchmark points.\n\n"
        "When to Use 0.30 vs. 0.70: Lowering to 0.30 catches +3 additional frauds (+$11.85 prevented) at the cost "
        "of +14 extra false positives (+17 total alerts)—appropriate only during elevated-risk windows. Raising to "
        "0.70 saves 7 false positives but forfeits $1,282.06 in prevented fraud loss."
    )
    add_wrapped_text(ax, 0.06, 0.25, rec_text, width=96, fontsize=9.2, line_spacing=0.020)
    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 7: Limitations
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "LIMITATIONS", 7)
    add_section_title(ax, 0.90, "Key Limitations & Analytical Constraints",
                      "Scope boundaries to consider before production deployment")

    lim_rows = [
        ["Extreme Class Imbalance\n(0.1667% Fraud)", "Only 473 fraud cases exist in 283,726 clean transactions; small shifts in\nthresholds can swing precision and analyst workload."],
        ["Anonymised PCA Features\n(V1–V28)", "Principal components protect cardholder privacy but limit direct business\nexplainability (e.g., merchant category or geography cannot be named)."],
        ["Static 48-Hour Snapshot", "Time covers ~48 hours of European cardholder activity; Hour_of_Day is\nrelative to capture start, not wall-clock time, and lacks seasonality."],
        ["Power BI PDF Export Quirk", "In fraud_risk_dashboard_2.pdf, Page 2's Segment Risk Summary table\nslightly truncates in Power BI's static PDF exporter; full tables live in .pbix."],
    ]
    draw_table(ax, (0.06, 0.44, 0.88, 0.38),
               ["Limitation", "Impact & Mitigation"],
               lim_rows, col_widths=[0.28, 0.72], font_size=8.6)

    pdf.savefig(fig)
    plt.close(fig)

    # =========================================================================
    # PAGE 8: Next Steps & Roadmap
    # =========================================================================
    fig, ax = new_page()
    add_header_footer(ax, "NEXT STEPS & ROADMAP", 8)
    add_section_title(ax, 0.90, "Next Steps & Production Roadmap",
                      "From offline capstone to live Payments Risk Operations")

    road_rows = [
        ["1. Real-Time Scoring\nIntegration", "Deploy fraud_model.joblib behind a low-latency scoring API so transactions\nare scored pre-authorisation using the 0.50 default threshold."],
        ["2. Analyst Feedback\nLoop", "Capture dispositions (confirmed fraud vs false positive) from the P1/P2/P3\nreview queue to continuously refine threshold and segment rules."],
        ["3. Drift & Spike\nMonitoring", "Schedule 02c_volume_spike_30day_production.sql daily and monitor\nfeature/score drift (PSI) alongside segment fraud-rate shifts."],
        ["4. Periodic Retraining\n& Calibration", "Retrain HistGradientBoostingClassifier quarterly with CalibratedClassifierCV\nto keep probabilities well-calibrated as fraud tactics evolve."],
    ]
    draw_table(ax, (0.06, 0.44, 0.88, 0.38),
               ["Roadmap Pillar", "Planned Action & Operational Value"],
               road_rows, col_widths=[0.26, 0.74], font_size=8.6)

    pdf.savefig(fig)
    plt.close(fig)

print(f"Generated {OUT_PDF}")
