#!/usr/bin/env python3
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

fig, ax = plt.subplots(figsize=(15.0, 8.2), dpi=300)
ax.set_xlim(0, 100)
ax.set_ylim(0, 100)
ax.axis("off")
fig.patch.set_facecolor("white")

def rbox(x, y, w, h, fc="#FFFFFF", ec="#64748B", lw=1.3, ls="-", pad=0.25, rad=0.8):
    ax.add_patch(FancyBboxPatch(
        (x + pad, y + pad), w - 2*pad, h - 2*pad,
        boxstyle=f"round,pad={pad},rounding_size={rad}",
        facecolor=fc, edgecolor=ec, linewidth=lw, linestyle=ls
    ))

def arrow_v(x, y1, y2):
    ax.annotate("", xy=(x, y2), xytext=(x, y1),
                arrowprops=dict(arrowstyle="-|>", color="#1E293B", lw=1.3, mutation_scale=11))

# Title
ax.text(50, 96.8,
        "PLSQL-FINOPS V2: Cross-Engine In-Database Procedural Taxonomy & Cloud FinOps Workflow",
        ha="center", va="center", fontsize=12.2, fontweight="bold", color="#0F172A")

# Left Zone: Frameless Bold Uppercase Phase Labels
phases = [
    (82.5, "PHASE 1:\nWORKLOAD &\nDATA LAYER"),
    (66.2, "PHASE 2:\nPARITY &\nISOLATION GATE"),
    (44.0, "PHASE 3:\n7-MODULE\nPROCEDURAL\nTAXONOMY"),
    (13.8, "PHASE 4:\n4-ENGINE\nCLOUD/PREM\n& FINOPS"),
]
for py, ptxt in phases:
    ax.text(7.2, py, ptxt, ha="center", va="center", fontsize=8.3, fontweight="bold", color="#0F172A")

# Tier 1: Workload & Data Layer
rbox(14.5, 72.0, 66.0, 21.0, fc="#F1F5F9", ec="#64748B", lw=1.4)
ax.text(47.5, 90.3, "SYNTHETIC BIG DATA WORKLOAD & BENCHMARK PIPELINE (1M-100M Rows | 1-100 GB)",
        ha="center", va="center", fontsize=8.6, fontweight="bold", color="#0F172A")

t1_cards = [
    ("TPC-DI / TPC-H", "Fact & Master Tables"),
    ("Uniform vs. Zipfian", "80/20 Skewed Keys"),
    ("Nested JSON & Parquet", "5-50 GB on GCS"),
    ("Dirty Records & PII", "5-15% Error Injection"),
]
for i, (ct, cs) in enumerate(t1_cards):
    cx = 15.7 + i * 16.0
    rbox(cx, 74.0, 15.2, 13.5, fc="#FFFFFF", ec="#64748B", lw=1.1)
    ax.text(cx + 7.6, 82.6, ct, ha="center", va="center", fontsize=7.6, fontweight="bold", color="#0F172A")
    ax.text(cx + 7.6, 77.6, cs, ha="center", va="center", fontsize=6.9, color="#334155")

arrow_v(47.5, 72.0, 69.2)

# Tier 2: Strict Ceteris Paribus Gate
rbox(14.5, 63.2, 66.0, 5.8, fc="#334155", ec="#0F172A", lw=1.5)
ax.text(47.5, 66.1,
        "STRICT CETERIS PARIBUS GATE: Cold/Warm Cache Flush, Isolated OS Session Capture & Locked n2-standard-8 / SSD Parity",
        ha="center", va="center", fontsize=7.5, fontweight="bold", color="#FFFFFF")

# Tier 3: 7-Module Cross-Engine Procedural Taxonomy (M1-M7)
modules = [
    ("M1:\nBatch & ELT",   "BULK/FORALL\nvs UNNEST",       "Memory vs\nContext CPU",   "#F8FAFC", "#64748B", "--"),
    ("M2:\nData Gravity",  "Co-located\nFilter Proc",      "DB Core vs\nGCP Egress",   "#EFF6FF", "#2563EB", "-"),
    ("M3:\nHybrid JSON",   "GCS External +\nJSON/Parquet", "Read Latency\nvs Zero Redo","#E6FFFA", "#0D9488", "-"),
    ("M4:\nGovernance",    "Error Log &\nPII Redact",      "Policy CPU\nvs Full Rerun","#CCFBF1", "#0D9488", "-"),
    ("M5:\nParallelism",   "Chunked\nDOP 4 / 8",           "Speedup vs\nSpawn Cost",   "#EFF6FF", "#2563EB", "-"),
    ("M6:\nSkew Caching",  "Result Cache\n& Memoize",      "Shared RAM\nvs Skew CPU",  "#F1F5F9", "#475569", "-"),
    ("M7:\nCompression",   "Hybrid/TOAST\n& Partition",    "Compress CPU\nvs Cloud IOPS","#CCFBF1","#0D9488", "-"),
]
mw = 9.05
gap = 0.38
for i, (mtitle, mmech, mtrade, mfc, mec, mls) in enumerate(modules):
    mx = 14.6 + i * (mw + gap)
    arrow_v(mx + mw/2, 63.2, 59.8)
    rbox(mx, 28.5, mw, 31.0, fc=mfc, ec=mec, lw=1.4, ls=mls)
    ax.text(mx + mw/2, 54.8, mtitle, ha="center", va="center", fontsize=7.2, fontweight="bold", color="#0F172A")
    ax.plot([mx + 0.7, mx + mw - 0.7], [50.2, 50.2], color=mec, lw=0.8)
    ax.text(mx + mw/2, 44.5, mmech, ha="center", va="center", fontsize=6.6, fontweight="bold", color="#1E293B")
    ax.plot([mx + 0.7, mx + mw - 0.7], [38.8, 38.8], color=mec, lw=0.8, ls=":")
    ax.text(mx + mw/2, 33.5, mtrade, ha="center", va="center", fontsize=6.4, color="#334155")

arrow_v(47.5, 28.5, 25.2)

# Tier 4: 4-Engine Execution Matrix & Multi-Regime FinOps Model
rbox(14.5, 3.2, 66.0, 21.8, fc="#E6FFFA", ec="#0D9488", lw=1.5)
ax.text(47.5, 22.2,
        "4-ENGINE EXECUTION MATRIX & MULTI-REGIME FINOPS MODEL (ON-PREMISE VS. GOOGLE CLOUD)",
        ha="center", va="center", fontsize=8.3, fontweight="bold", color="#0F172A")

engines = [
    ("Oracle EE", "(PL/SQL)", "Commercial\nBYOL & Incl."),
    ("PostgreSQL", "(PL/pgSQL)", "Open-Source\nEnterprise"),
    ("MySQL 8.4", "(Stored Proc)", "Row-Oriented\nOLTP Baseline"),
    ("DuckDB", "(Vectorized)", "Zero-License\nOLAP Offload"),
    ("FinOps & Payback", "(3-Regime)", "C_On-Prem, C_Cloud\n& T_payback"),
]
for i, (et, esub, edesc) in enumerate(engines):
    ex = 15.6 + i * 12.8
    rbox(ex, 5.0, 12.2, 14.8, fc="#FFFFFF", ec="#0D9488", lw=1.2)
    ax.text(ex + 6.1, 16.8, et, ha="center", va="center", fontsize=7.3, fontweight="bold", color="#0F766E")
    ax.text(ex + 6.1, 13.5, esub, ha="center", va="center", fontsize=6.7, fontweight="bold", color="#1E293B")
    ax.text(ex + 6.1, 8.5, edesc, ha="center", va="center", fontsize=6.4, color="#334155")

# Right Zone: Nested Amber Experimental Campaign & Reproducibility Sidebar
rbox(81.8, 3.2, 17.0, 89.8, fc="#F1F5F9", ec="#64748B", lw=1.4)
ax.text(90.3, 89.2, "CAMPAIGN &\nREPRODUCIBILITY\nAUDIT", ha="center", va="center", fontsize=8.0, fontweight="bold", color="#0F172A")

rbox(82.8, 15.2, 15.0, 69.5, fc="#FEF3C7", ec="#D97706", lw=1.5)
audit_text = (
    "Multi-Engine Telemetry\n(V$MYSTAT, pg_stat_io,\nPerf Schema, DuckDB)\n\n"
    "Unit Economics\n(USD / 1M Rows &\nUSD / GB)\n\n"
    "3-Regime Rate Cards\n($0.388 OS/BYOL vs\n$1.420 License-Incl.)\n\n"
    "Migration Payback\nHorizon (T_payback)\n\n"
    "10-Run Isolated Median\n& Wilcoxon + Holm\n(p < 0.05)\n\n"
    "4-Engine Pareto\nFrontier"
)
ax.text(90.3, 50.0, audit_text, ha="center", va="center", fontsize=6.8, fontweight="bold", color="#78350F")

rbox(82.8, 4.6, 15.0, 9.2, fc="#FFFFFF", ec="#64748B", lw=1.1)
ax.text(90.3, 9.2, "Vector PDF + IEEE TCC\nOverleaf ZIP +\nSHA-256 V2 Manifest",
        ha="center", va="center", fontsize=6.7, fontweight="bold", color="#0F172A")

out_pdf = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS-V2/00_manuscript/figures/fig1_plsql_finops_v2_workflow.pdf"
out_png = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS-V2/07_experiments_v2/figures_pdf/fig1_plsql_finops_v2_workflow.png"
NewDir = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS-V2/07_experiments_v2/figures_pdf"
import os
os.makedirs(NewDir, exist_ok=True)
plt.savefig(out_pdf, format="pdf", bbox_inches="tight")
plt.savefig(out_png, format="png", dpi=300, bbox_inches="tight")
print(f"[OK] Saved Vector PDF -> {out_pdf}")