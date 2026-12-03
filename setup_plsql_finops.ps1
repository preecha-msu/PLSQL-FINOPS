# ==============================================================================
# PLSQL-FINOPS: End-to-End Q1 Research Workspace, Overleaf ZIP & GitHub Sync
# Repository: https://github.com/preecha-msu/PLSQL-FINOPS.git
# Default Project Root: D:\Research\PLSQL-FINOPS
# ==============================================================================
param(
    [string]$ProjectRoot = "D:\Research\PLSQL-FINOPS",
    [string]$GitRemoteUrl = "https://github.com/preecha-msu/PLSQL-FINOPS.git",
    [switch]$SkipGitPush
)

$ErrorActionPreference = "Stop"
Write-Host "==> [1/6] Initializing PLSQL-FINOPS Workspace at: $ProjectRoot" -ForegroundColor Cyan

$dirs = @(
    "00_manuscript\figures",
    "00_manuscript\tables",
    "01_workloads\tpc_di_tpch",
    "01_workloads\nested_json_gcs",
    "01_workloads\dirty_pii_injector",
    "02_plsql_taxonomy\m1_batch_elt",
    "02_plsql_taxonomy\m2_data_gravity",
    "02_plsql_taxonomy\m3_hybrid_json_gcs",
    "02_plsql_taxonomy\m4_governance_errlog",
    "02_plsql_taxonomy\m5_parallel_execute",
    "03_testbed_infra\on_premise_docker",
    "03_testbed_infra\gcp_compute_terraform",
    "04_telemetry_finops\sql_mystat_collectors",
    "04_telemetry_finops\finops_3regime_models",
    "05_advisor_cli",
    "06_experiments_results\raw_logs",
    "06_experiments_results\processed_csv",
    "06_experiments_results\figures_pdf",
    "configs",
    "tools"
)

New-Item -ItemType Directory -Force -Path $ProjectRoot | Out-Null
foreach ($d in $dirs) {
    $fullDir = Join-Path $ProjectRoot $d
    New-Item -ItemType Directory -Force -Path $fullDir | Out-Null
    $keepFile = Join-Path $fullDir ".gitkeep"
    if (-not (Test-Path $keepFile)) { Set-Content -Path $keepFile -Value "" -Encoding UTF8 }
}

Write-Host "==> [2/6] Writing .gitignore, README.md, WORKFLOW_CHECKLIST.md & Configs..." -ForegroundColor Cyan

$gitignore = @"
# Large Synthetic Datasets & Raw Dumps
01_workloads/**/*.csv
01_workloads/**/*.json
01_workloads/**/*.parquet
*.dmp
*.log
*.aux
*.bbl
*.blg
*.out
*.toc

# Cloud Credentials & Secrets
*.pem
*.key
*service-account*.json
.env
.terraform/
*.tfstate*

# Python Cache & Virtual Environments
__pycache__/
.venv/
venv/
"@
Set-Content -Path (Join-Path $ProjectRoot ".gitignore") -Value $gitignore -Encoding UTF8

$readme = @"
# PLSQL-FINOPS
**A Two-Dimensional Taxonomy and Empirical Cost–Performance Benchmark of In-Database Big Data Processing Across On-Premise and Google Cloud Infrastructures**

- **Principal Investigator:** Preecha Noiumkar (Department of Information Technology, Faculty of Informatics, Mahasarakham University)
- **Repository:** https://github.com/preecha-msu/PLSQL-FINOPS

## Directory Architecture (Q1 Reproducible Artifact)
- `00_manuscript/` : Overleaf-ready LaTeX source (`main.tex`, `references.bib`, `figures/`, `tables/`)
- `01_workloads/` : Deterministic synthetic dataset generators (1M–100M rows; Uniform & Zipfian skew; Nested JSON 5–50 GB; Dirty/PII records)
- `02_plsql_taxonomy/` : Baseline vs. PL/SQL implementations across Modules M1–M5
- `03_testbed_infra/` : Locked vCPU/RAM/SSD parity configurations for On-Premise Linux & Google Cloud (GCE + GCS)
- `04_telemetry_finops/` : `V`$MYSTAT` / `V`$SESSTAT` kernel profilers and 3-Regime Parametric FinOps equations
- `05_advisor_cli/` : Practical decision-support calculator (`plsql_finops_advisor.py`) for enterprise cloud migration
- `06_experiments_results/` : 10-seed raw CSV telemetry, Wilcoxon statistical audits, and Vector PDF plots
"@
Set-Content -Path (Join-Path $ProjectRoot "README.md") -Value $readme -Encoding UTF8

$checklist = @"
# PLSQL-FINOPS Master Research & Grant Execution Checklist

- [x] **Phase 0: Workspace & Overleaf Initialization**
  - [x] Directory structure (`00_manuscript` to `06_experiments_results`)
  - [x] Unified Publication Style Figure 1 (`fig1_plsql_finops_workflow.pdf`)
  - [x] Overleaf compilable archive (`PLSQL-FINOPS-Overleaf-Q1.zip`) & SHA-256 manifest
- [ ] **Phase 1: Workload & Synthetic Data Pipeline (Months 1–3)**
  - [ ] Generate structured TPC-DI/TPC-H fact tables (`SF = 1, 10, 100 GB`)
  - [ ] Generate Uniform vs. Zipfian (80/20) skewed distributions
  - [ ] Generate Nested JSON logs (`5–50 GB`) on Google Cloud Storage (GCS)
  - [ ] Inject 5% and 15% dirty records + PII columns
- [ ] **Phase 2: Unbiased Parity Testbeds & M1–M5 Implementation (Months 4–6)**
  - [ ] Lock vCPU, RAM, NVMe/SSD parity on On-Premise Server and Google Compute Engine (GCE)
  - [ ] Implement Cold/Warm Buffer Cache flush gate & Resource Manager 60% CPU cap
  - [ ] Implement M1 (`BULK COLLECT`/`FORALL`), M2 (Data Gravity), M3 (GCS External Table + JSON), M4 (`DBMS_ERRLOG` + Redaction), M5 (`DBMS_PARALLEL_EXECUTE`)
- [ ] **Phase 3: 10-Run Telemetry & 3-Regime FinOps Audit (Months 7–9)**
  - [ ] Execute 10-run Cold & Warm campaigns collecting `V`$MYSTAT` and GCP Monitoring metrics
  - [ ] Evaluate 3-Regime FinOps models (On-Prem CapEx, GCP OpEx, OCI/BYOL Sensitivity)
  - [ ] Run paired Wilcoxon signed-rank tests (`p < 0.05`) & Break-Even Utilization solver
- [ ] **Phase 4: Decision-Support Release & Q1 Submission (Months 10–12)**
  - [ ] Finalize `PLSQL-FINOPS Advisor CLI` with enterprise discount parameterization
  - [ ] Compile final Q1 manuscript, verify SHA-256 hashes, and push artifact to GitHub
"@
Set-Content -Path (Join-Path $ProjectRoot "WORKFLOW_CHECKLIST.md") -Value $checklist -Encoding UTF8

$rateCardsYaml = @"
# 3-Regime Parametric FinOps Rate Cards (USD Baseline - Configurable Discount)
on_premise:
  server_hw_usd: 14500.0
  lifecycle_years: 5
  hours_per_year: 8760
  annual_admin_facility_usd: 4800.0
  power_kw_full_load: 0.45
  electricity_usd_per_kwh: 0.12
  cores_total: 8

google_cloud_gcp:
  instance_family: "n2-standard-8"
  vcpu_count: 8
  compute_usd_per_hour_byol: 0.388
  compute_usd_per_hour_license_included: 1.420
  ssd_storage_usd_per_gb_month: 0.170
  gcs_standard_usd_per_gb_month: 0.020
  internet_egress_usd_per_gb: 0.085

oci_native_sensitivity:
  ocpu_equivalent_vcpu: 8
  compute_usd_per_hour_byol: 0.216
  egress_free_tier_tb: 10.0
  egress_overage_usd_per_gb: 0.0085
"@
Set-Content -Path (Join-Path $ProjectRoot "configs\finops_rate_cards.yaml") -Value $rateCardsYaml -Encoding UTF8

Write-Host "==> [3/6] Creating V`$MYSTAT SQL Profiler & PLSQL-FINOPS Advisor CLI..." -ForegroundColor Cyan

$sqlProfiler = @"
-- =============================================================================
-- PLSQL-FINOPS Kernel Telemetry Collector (V`$MYSTAT + PGA + CPU/Elapsed Time)
-- =============================================================================
CREATE TABLE plsql_finops_telemetry_log (
    run_id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    module_code       VARCHAR2(16),
    cache_mode        VARCHAR2(10),
    scale_gb          NUMBER,
    rows_processed    NUMBER,
    elapsed_sec       NUMBER(12,4),
    cpu_sec           NUMBER(12,4),
    pga_max_mb        NUMBER(12,2),
    logical_gets      NUMBER,
    physical_reads    NUMBER,
    captured_at       TIMESTAMP DEFAULT SYSTIMESTAMP
);
"@
Set-Content -Path (Join-Path $ProjectRoot "04_telemetry_finops\sql_mystat_collectors\init_telemetry_schema.sql") -Value $sqlProfiler -Encoding UTF8

$advisorPy = @"
#!/usr/bin/env python3
"""PLSQL-FINOPS Practical Decision-Support CLI Calculator."""
import argparse

def compute_costs(rows_millions, exec_sec, cpu_cores_used, egress_gb, discount_pct=0.0):
    t_hr = exec_sec / 3600.0
    disc = 1.0 - (discount_pct / 100.0)
    # Regime A: On-Premise Amortized CapEx + Power
    hourly_hw_maint = ((14500.0 / (5 * 8760)) + (4800.0 / 8760)) * (cpu_cores_used / 8.0)
    power_cost = 0.45 * t_hr * 0.12
    c_onprem = (hourly_hw_maint * t_hr) + power_cost

    # Regime B: Google Cloud (GCP BYOL vs License-Included + Egress)
    c_gcp_byol = ((0.388 * disc) * t_hr) + (egress_gb * 0.085 * disc)
    c_gcp_incl = ((1.420 * disc) * t_hr) + (egress_gb * 0.085 * disc)

    return {
        "onprem_usd": round(c_onprem, 5),
        "gcp_byol_usd": round(c_gcp_byol, 5),
        "gcp_incl_usd": round(c_gcp_incl, 5),
        "gcp_byol_per_1m_rows": round(c_gcp_byol / max(rows_millions, 1e-6), 5)
    }

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="PLSQL-FINOPS Break-Even & Unit Cost Advisor")
    parser.add_argument("--rows-m", type=float, default=10.0, help="Rows processed (Millions)")
    parser.add_argument("--sec", type=float, default=45.0, help="Execution time (seconds)")
    parser.add_argument("--cores", type=float, default=4.0, help="Active DB vCPUs")
    parser.add_argument("--egress-gb", type=float, default=0.5, help="Network egress (GB)")
    parser.add_argument("--discount", type=float, default=0.0, help="Enterprise cloud discount (%)")
    args = parser.parse_args()
    res = compute_costs(args.rows_m, args.sec, args.cores, args.egress_gb, args.discount)
    print("=== PLSQL-FINOPS Cost Audit Summary ===")
    for k, v in res.items():
        print(f"  {k:24s}: ${v:.5f}")
"@
Set-Content -Path (Join-Path $ProjectRoot "05_advisor_cli\plsql_finops_advisor.py") -Value $advisorPy -Encoding UTF8

Write-Host "==> [4/6] Writing LaTeX Manuscript, BibTeX, Table & Generating Vector Figure 1..." -ForegroundColor Cyan

$pyFigBuilder = @'
import os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

out_pdf = os.path.join("00_manuscript", "figures", "fig1_plsql_finops_workflow.pdf")
fig, ax = plt.subplots(figsize=(14, 7.8), dpi=300)
ax.set_xlim(0, 100); ax.set_ylim(0, 100); ax.axis('off')
fig.patch.set_facecolor('white')

def draw_box(x, y, w, h, facecolor='#FFFFFF', edgecolor='#64748B', lw=1.3, ls='-', pad=0.4, zorder=2):
    box = FancyBboxPatch((x + pad, y + pad), w - 2*pad, h - 2*pad,
                         boxstyle=f"round,pad={pad},rounding_size=0.9",
                         facecolor=facecolor, edgecolor=edgecolor, linewidth=lw, linestyle=ls, zorder=zorder)
    ax.add_patch(box)

ax.text(50, 96.8, "PLSQL-FINOPS: Two-Dimensional Taxonomy & Empirical On-Premise vs. Google Cloud Workflow",
        ha='center', va='center', fontsize=12.5, fontweight='bold', color='#0F172A')

for y_pos, txt in [(81.5, "PHASE 1:\nWORKLOAD &\nDATA LAYER"), (65.5, "PHASE 2:\nPARITY &\nCONTROL GATE"),
                   (43.5, "PHASE 3:\nPL/SQL TAXONOMY\nENGINE (M1-M5)"), (14.5, "PHASE 4:\nGCP / ON-PREM &\nFINOPS MODEL")]:
    ax.text(7.5, y_pos, txt, ha='center', va='center', fontsize=8.5, fontweight='bold', color='#1E293B', linespacing=1.25)

draw_box(15.5, 71.0, 64.0, 22.0, facecolor='#F8FAFC', edgecolor='#64748B', lw=1.4)
ax.text(47.5, 90.3, "SYNTHETIC BIG DATA WORKLOAD & BENCHMARK PIPELINE", ha='center', va='center', fontsize=9.2, fontweight='bold', color='#0F172A')
cw, gap, start_x = 14.8, 0.9, 16.8
for i, (t, s) in enumerate([("TPC-DI / TPC-H\nFact Tables", "Structured OLAP/ELT"), ("Uniform vs.\nZipfian Skew", "80/20 Hot-Key Stress"),
                             ("Nested JSON Logs\n(5 - 50 GB)", "Semi-Structured Lake"), ("Dirty Data (5-15%)\n& PII Columns", "Error & Policy Test")]):
    cx = start_x + i * (cw + gap)
    draw_box(cx, 76.8, cw, 11.2, facecolor='#FFFFFF', edgecolor='#64748B', lw=1.1, zorder=3)
    ax.text(cx + cw/2, 83.8, t, ha='center', va='center', fontsize=7.8, fontweight='bold', color='#1E293B', zorder=4)
    ax.text(cx + cw/2, 78.8, s, ha='center', va='center', fontsize=6.9, color='#475569', zorder=4)

draw_box(16.8, 72.2, 61.4, 3.8, facecolor='#E2E8F0', edgecolor='#94A3B8', lw=0.9, pad=0.25, zorder=3)
ax.text(47.5, 74.1, "Scale Factors: 1M - 100M Rows (SF = 1 - 100 GB)  |  Row-by-Row / App-Tier Baseline vs. PL/SQL Pairwise Mapping",
        ha='center', va='center', fontsize=7.4, fontweight='bold', color='#1E293B', zorder=4)

ax.annotate("", xy=(47.5, 68.2), xytext=(47.5, 71.0), arrowprops=dict(arrowstyle="-|>", color='#1E293B', lw=1.5, mutation_scale=12))
draw_box(15.5, 62.5, 64.0, 5.7, facecolor='#E2E8F0', edgecolor='#1E293B', lw=1.5, pad=0.3)
ax.text(47.5, 65.35, "UNBIASED PARITY GATE: Cold/Warm Buffer Cache Flush, Safety CPU Headroom & Locked vCPU/RAM/SSD Spec",
        ha='center', va='center', fontsize=7.9, fontweight='bold', color='#0F172A')

ax.plot([47.5, 47.5], [62.5, 60.2], color='#1E293B', lw=1.4)
m_w, m_gap, m_start = 11.9, 0.8, 16.2
centers_m = [m_start + i * (m_w + m_gap) + m_w/2 for i in range(5)]
ax.plot([centers_m[0], centers_m[-1]], [60.2, 60.2], color='#1E293B', lw=1.3)
for cx in centers_m:
    ax.annotate("", xy=(cx, 57.8), xytext=(cx, 60.2), arrowprops=dict(arrowstyle="-|>", color='#1E293B', lw=1.2, mutation_scale=10))

draw_box(15.5, 29.0, 64.0, 29.5, facecolor='#F8FAFC', edgecolor='#94748B'[0:0]+'#94A3B8', lw=1.0, ls='--')
modules = [
    ("M1: Batch & ELT", "BULK COLLECT\n& FORALL /\nPipelined Func", "Save: CPU Switch\nCost: PGA Memory", '#FFFFFF', '#64748B', '--'),
    ("M2: Data Gravity", "In-DB Filtering\n& Aggregation\nStored Procs", "Save: GCP Egress\nCost: DB vCPU", '#EFF6FF', '#2563EB', '-'),
    ("M3: Hybrid JSON", "External Tables\non GCS &\nJSON_TABLE", "Save: Storage Dup\nCost: GCS I/O", '#CCFBF1', '#0D9488', '-'),
    ("M4: Governance", "DBMS_ERRLOG,\nACID & VPD /\nDBMS_REDACT", "Save: Batch Redo\nCost: Policy CPU", '#EFF6FF', '#2563EB', '-'),
    ("M5: Parallelism", "DBMS_PARALLEL\n_EXECUTE &\nRes. Manager", "Save: Wall Time\nCost: IOPS / Lock", '#FFFFFF', '#64748B', '--')
]
for i, (mt, mm, mtr, fc, ec, ls) in enumerate(modules):
    mx = m_start + i * (m_w + m_gap)
    draw_box(mx, 30.2, m_w, 27.4, facecolor=fc, edgecolor=ec, lw=1.5, ls=ls, zorder=3)
    ax.text(mx + m_w/2, 54.4, mt, ha='center', va='center', fontsize=7.7, fontweight='bold', color='#0F172A', zorder=4)
    ax.plot([mx + 0.8, mx + m_w - 0.8], [51.8, 51.8], color=ec, lw=0.9, zorder=4)
    ax.text(mx + m_w/2, 45.2, mm, ha='center', va='center', fontsize=7.2, color='#1E293B', linespacing=1.25, zorder=4)
    ax.plot([mx + 0.8, mx + m_w - 0.8], [38.2, 38.2], color=ec, lw=0.9, ls=':', zorder=4)
    ax.text(mx + m_w/2, 34.0, mtr, ha='center', va='center', fontsize=6.8, fontweight='bold', color='#334155', linespacing=1.25, zorder=4)

ax.annotate("", xy=(47.5, 25.0), xytext=(47.5, 29.0), arrowprops=dict(arrowstyle="-|>", color='#0D9488', lw=1.6, mutation_scale=12))
draw_box(15.5, 3.5, 64.0, 21.5, facecolor='#E6FFFA', edgecolor='#0D9488', lw=1.5)
ax.text(47.5, 22.3, "ON-PREMISE VS. GOOGLE CLOUD TESTBED & 3-REGIME FINOPS MODEL", ha='center', va='center', fontsize=9.0, fontweight='bold', color='#0F172A')
for i, (nt, ns) in enumerate([("On-Premise Server", "Fixed vCPU / NVMe SSD\nLinux Docker / KVM"), ("Google Cloud (GCP)", "GCE Standard VM +\nPersistent SSD + GCS"),
                               ("Amortized CapEx", "5-Yr HW, Maint, Power\nModel (C_On-Prem)"), ("3-Regime FinOps", "GCP vs. OCI Native\nBYOL vs. Included")]):
    nx = start_x + i * (cw + gap)
    draw_box(nx, 5.5, cw, 14.2, facecolor='#FFFFFF', edgecolor='#0D9488', lw=1.3, zorder=3)
    ax.text(nx + cw/2, 15.6, nt, ha='center', va='center', fontsize=7.8, fontweight='bold', color='#0F766E', zorder=4)
    ax.text(nx + cw/2, 9.8, ns, ha='center', va='center', fontsize=6.9, color='#1E293B', linespacing=1.25, zorder=4)

ax.annotate("", xy=(81.2, 65.35), xytext=(79.5, 65.35), arrowprops=dict(arrowstyle="-|>", color='#64748B', lw=1.3, mutation_scale=10))
ax.annotate("", xy=(81.2, 14.2), xytext=(79.5, 14.2), arrowprops=dict(arrowstyle="-|>", color='#0D9488', lw=1.3, mutation_scale=10))

draw_box(81.2, 3.5, 17.6, 89.5, facecolor='#F8FAFC', edgecolor='#64748B', lw=1.4)
ax.text(90.0, 89.2, "GRANT DELIVERABLES\n& FINOPS AUDIT", ha='center', va='center', fontsize=8.4, fontweight='bold', color='#0F172A', linespacing=1.2)
draw_box(82.3, 18.0, 15.4, 67.2, facecolor='#FFFBEB', edgecolor='#D97706', lw=1.5, zorder=3)
for ay, ah, ab in [(79.5, "Kernel Telemetry:", "V$MYSTAT, PGA Peak,\nLogical/Phys I/O, Egress"),
                   (67.0, "Unit FinOps Metrics:", "USD / 1M Rows &\nUSD / GB Processed"),
                   (54.5, "3-Regime Rate Cards:", "GCP, OCI & On-Prem\n(BYOL vs. Included)"),
                   (41.5, "Statistical Rigor:", "10-Run Median, IQR &\nWilcoxon p < 0.05"),
                   (27.5, "Decision Outputs:", "Break-Even Utilization\n& FinOps Advisor CLI")]:
    ax.text(90.0, ay + 2.3, ah, ha='center', va='center', fontsize=7.5, fontweight='bold', color='#92400E', zorder=4)
    ax.text(90.0, ay - 2.3, ab, ha='center', va='center', fontsize=6.9, color='#1E293B', linespacing=1.2, zorder=4)

ax.annotate("", xy=(90.0, 14.5), xytext=(90.0, 18.0), arrowprops=dict(arrowstyle="-|>", color='#D97706', lw=1.3, mutation_scale=10), zorder=4)
draw_box(82.3, 5.2, 15.4, 9.3, facecolor='#FFFFFF', edgecolor='#64748B', lw=1.2, zorder=3)
ax.text(90.0, 9.85, "CSV Logs -> Vector PDF\n-> Q1 Overleaf LaTeX &\nSHA-256 GitHub Artifact", ha='center', va='center', fontsize=6.9, fontweight='bold', color='#0F172A', zorder=4)

plt.tight_layout(pad=0.2)
plt.savefig(out_pdf, format='pdf', bbox_inches='tight')
plt.close(fig)
print("Generated:", out_pdf)
'@
Set-Content -Path (Join-Path $ProjectRoot "tools\generate_fig1_vector.py") -Value $pyFigBuilder -Encoding UTF8


$tab1Tex = @'
\begin{table*}[!htbp]
\centering
\caption{Two-dimensional \textbf{PLSQL-FINOPS} taxonomy mapping in-database procedural mechanisms to synthetic benchmark workloads and computational--financial cost trade-offs.}
\label{tab:taxonomy_matrix}
\footnotesize
\setlength{\tabcolsep}{4pt}
\renewcommand{\arraystretch}{1.18}
\begin{tabular}{@{}p{2.7cm}p{3.0cm}p{3.2cm}p{3.0cm}p{3.0cm}@{}}
\toprule
\textbf{Taxonomy Module} & \textbf{PL/SQL Mechanism} & \textbf{Synthetic Benchmark Workload} & \textbf{Cost Reduction (Savings)} & \textbf{Incurred Cost / Trade-off} \\
\midrule
\textbf{M1: High-Volume Ingestion \& ELT} & \texttt{BULK COLLECT}, \texttt{FORALL}, Pipelined Functions & TPC-DI/TPC-H Fact tables ($10^6$--$10^8$ rows; Uniform \& Zipfian skew) & Eliminates SQL--PL/SQL context-switching CPU overhead and staging I/O & Peak session PGA memory footprint bounded via \texttt{LIMIT} batch size \\
\addlinespace[3pt]
\textbf{M2: In-Database Data Gravity} & Stored procedures for selective filtering \& aggregation & 100M-row raw ledger/sensor logs filtered to $1\%$ high-selectivity output & Cuts Google Cloud network egress fees ($D_{\mathrm{egress}}$) and WAN latency & Consumes higher-priced RDBMS compute cores ($u_{\mathrm{CPU}}$) \\
\addlinespace[3pt]
\textbf{M3: Hybrid \& Semi-Structured} & External Tables on GCS + \texttt{JSON\_TABLE} / \texttt{JSON\_OBJECT\_T} & Nested JSON logs ($5$--$50$~GB on GCS) joined with relational master tables & Avoids duplicate relational storage allocation and ETL pipeline maintenance & Cross-tier object-storage read latency and GCS API request cost \\
\addlinespace[3pt]
\textbf{M4: Quality \& Governance} & \texttt{DBMS\_ERRLOG}, ACID savepoints, VPD \& \texttt{DBMS\_REDACT} & Fact streams injected with $5\%$--$15\%$ dirty records and PII columns & Prevents full-batch rollback re-runs and regulatory compliance penalties & Per-row runtime policy evaluation CPU and error-table redo I/O \\
\addlinespace[3pt]
\textbf{M5: Parallel Orchestration} & \texttt{DBMS\_PARALLEL\_EXECUTE} + Resource Manager cap & Rolling account/inventory recalculation across $50$M--$100$M rows & Compresses wall-clock execution window without external Spark clusters & Concurrent IOPS contention and row-lock waits if uncapped \\
\bottomrule
\end{tabular}
\end{table*}

'@
Set-Content -Path (Join-Path $ProjectRoot "00_manuscript\tables\tab1_taxonomy_matrix.tex") -Value $tab1Tex -Encoding UTF8

$bibTex = @'
@article{sivarajah2017critical,
  author  = {Sivarajah, Uthayasankar and Kamal, Muhammad Mustafa and Irani, Zahir and Weerakkody, Vishanth},
  title   = {Critical analysis of {Big Data} challenges and analytical methods},
  journal = {Journal of Business Research},
  volume  = {70},
  pages   = {263--286},
  year    = {2017},
  doi     = {10.1016/j.jbusres.2016.08.001}
}

@inproceedings{myalapalli2015high,
  author    = {Myalapalli, Vamsi Krishna and Totakura, Pradeep Raj Savarapu},
  title     = {High performance {PL/SQL} programming},
  booktitle = {Proceedings of the IEEE International Conference on Pervasive Computing (ICPC)},
  pages     = {1--6},
  year      = {2015},
  doi       = {10.1109/PERVASIVE.2015.7087114}
}

@inproceedings{sridhar2017big,
  author    = {Sridhar, KT},
  title     = {Big Data Analytics Using {SQL}: Quo Vadis?},
  booktitle = {International Conference on Research and Practical Issues of Enterprise Information Systems (CONFENIS)},
  publisher = {Springer},
  pages     = {3--19},
  year      = {2017}
}

@article{nickerson2013method,
  author  = {Nickerson, Robert C. and Varshney, Upkar and Muntermann, Jan},
  title   = {A method for taxonomy development and its application in information systems},
  journal = {European Journal of Information Systems},
  volume  = {22},
  number  = {3},
  pages   = {336--359},
  year    = {2013},
  doi     = {10.1057/ejis.2012.26}
}

@article{duta2020in,
  author  = {Duta, Christian and Hirn, Denis and Grust, Torsten},
  title   = {Compiling {PL/SQL} Away: Lift-Off for Procedural Queries},
  journal = {Proceedings of the Conference on Innovative Data Systems Research (CIDR)},
  year    = {2020}
}

@article{hevner2004design,
  author  = {Hevner, Alan R. and March, Salvatore T. and Park, Jinsoo and Ram, Sudha},
  title   = {Design science in information systems research},
  journal = {MIS Quarterly},
  volume  = {28},
  number  = {1},
  pages   = {75--105},
  year    = {2004}
}

'@
Set-Content -Path (Join-Path $ProjectRoot "00_manuscript\references.bib") -Value $bibTex -Encoding UTF8

$mainTex = @'
\documentclass[10pt,a4paper]{article}
% =============================================================================
% PLSQL-FINOPS: Q1 MANUSCRIPT & RESEARCH PROPOSAL TEMPLATE (OVERLEAF READY)
% =============================================================================
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage{mathptmx}
\usepackage[scaled=0.90]{helvet}
\usepackage{courier}
\usepackage[a4paper,top=24mm,bottom=24mm,left=22mm,right=22mm,headheight=14pt]{geometry}
\usepackage{amsmath,amsfonts,amssymb}
\DeclareMathAlphabet{\mathcal}{OMS}{cmsy}{m}{n}
\usepackage{graphicx}
\usepackage{booktabs}
\usepackage{multirow}
\usepackage{array}
\usepackage{xcolor}
\usepackage{fancyhdr}
\usepackage{lastpage}
\usepackage{titlesec}
\usepackage{enumitem}
\usepackage[labelfont={bf,sf,small},textfont={sf,small},labelsep=period]{caption}
\usepackage{xurl}
\usepackage[colorlinks=true,linkcolor=blue!70!black,citecolor=blue!70!black,urlcolor=blue!70!black]{hyperref}

\definecolor{springerblue}{RGB}{0, 102, 153}

\pagestyle{fancy}
\fancyhf{}
\fancyhead[L]{\footnotesize\sffamily Noiumkar \quad \textit{PLSQL-FINOPS Research Framework \& Proposal}}
\fancyhead[R]{\footnotesize\sffamily Page \thepage\ of \pageref*{LastPage}}
\renewcommand{\headrulewidth}{0.4pt}

\titleformat{\section}{\large\sffamily\bfseries\color{springerblue}}{\thesection}{0.6em}{}
\titleformat{\subsection}{\normalsize\sffamily\bfseries}{\thesubsection}{0.6em}{}
\setlength{\parindent}{0pt}
\setlength{\parskip}{0.55em}
\sloppy
\emergencystretch=3em
\raggedbottom

\begin{document}

{\footnotesize\sffamily\color{springerblue}\textbf{RESEARCH FRAMEWORK \& PROPOSAL} \hfill \textbf{Target Q1 Venue: Journal of Big Data}}\\[0.8em]

{\LARGE\sffamily\bfseries PLSQL-FINOPS: A Two-Dimensional Taxonomy and Empirical Cost--Performance Benchmark of In-Database Big Data Processing Across On-Premise and Google Cloud Infrastructures}\\[0.9em]

{\large\textbf{Preecha Noiumkar\textsuperscript{1, *}}}\\[4pt]
{\small\itshape \textsuperscript{1}Department of Information Technology, Faculty of Informatics, Mahasarakham University, Maha Sarakham 44150, Thailand.\\
\textsuperscript{*}Correspondence: \href{mailto:preecha.n@msu.ac.th}{preecha.n@msu.ac.th} \quad | \quad GitHub: \url{https://github.com/preecha-msu/PLSQL-FINOPS}}\\[0.8em]

\noindent\rule{\textwidth}{0.8pt}
\begin{quote}
\small\sffamily
\textbf{\color{springerblue}Abstract}\\[0.3em]
\textbf{Background:} Brownfield enterprises migrating mission-critical relational workloads (1--100~GB per batch) to public clouds frequently encounter severe FinOps cost shocks driven by tuple-at-a-time procedural loops, cross-tier data egress, and asymmetric licensing rules. Existing literature classifies general Big Data challenges \cite{sivarajah2017critical} or isolated PL/SQL tuning syntax \cite{myalapalli2015high}, yet lacks a unified framework linking in-database procedural architectures to cloud-versus-premise economics.\\
\textbf{Methodology:} Following Design Science Research \cite{hevner2004design} and taxonomy synthesis principles \cite{nickerson2013method}, we propose \textbf{PLSQL-FINOPS}, a two-dimensional framework coupling five functional PL/SQL Big Data support modules (M1--M5) with a dual-level computational and 3-regime financial cost model. To eliminate proprietary hardware bias (e.g., Exadata Smart Scan), empirical benchmarks execute under locked vCPU, RAM, and SSD parity across an On-Premise Linux server and a neutral public cloud testbed on \textbf{Google Cloud Platform (GCE + Cloud Storage)}.\\
\textbf{Expected Outcomes:} Across synthetic TPC-DI/TPC-H, Zipfian-skewed, nested JSON ($5$--$50$~GB), and dirty/PII workloads ($10^6$--$10^8$ rows), PLSQL-FINOPS quantifies exact break-even utilization rates, unit processing costs ($\mathrm{USD}/10^6\text{ rows}$, $\mathrm{USD}/\text{GB}$), and Pareto frontiers under BYOL and License-Included regimes, accompanied by an open-source \texttt{PLSQL-FINOPS Advisor CLI} for enterprise cloud migration planning.\\[0.4em]
\noindent\textbf{Keywords:} In-database Big Data processing; PL/SQL optimization; Cloud FinOps; Data gravity; Google Cloud benchmark; Taxonomy synthesis
\end{quote}
\noindent\rule{\textwidth}{0.8pt}

\section{Introduction and Research Motivation}
While petabyte-scale unstructured analytics rely on distributed engines such as Apache Spark, empirical enterprise telemetry indicates that daily operational Big Data batches in banking, healthcare, telecommunications, and public-sector systems predominantly span $1$~GB to $100$~GB ($10^6$--$10^8$ rows) \cite{sridhar2017big}. Extracting relational master and transactional records across networks into external compute clusters introduces substantial serialization, network egress, and ACID-consistency penalties \cite{duta2020in}. Conversely, executing unoptimized procedural code inside high-cost relational database cores inflates cloud compute billing. \textbf{PLSQL-FINOPS} bridges this gap by establishing a rigorous taxonomy and unbiased empirical cost benchmark across On-Premise and Google Cloud infrastructures.

\begin{figure*}[!htbp]
\centering
\includegraphics[width=0.98\textwidth]{figures/fig1_plsql_finops_workflow.pdf}
\caption{End-to-end architecture and experimental campaign of \textbf{PLSQL-FINOPS}: Phase~1 synthetic Big Data pipeline ($10^6$--$10^8$ rows), Phase~2 unbiased parity gate, Phase~3 five-module PL/SQL taxonomy engine (M1--M5), and Phase~4 On-Premise vs.\ Google Cloud telemetry feeding 3-regime parametric FinOps auditing.}
\label{fig:workflow}
\end{figure*}

\section{Research Objectives}
\begin{enumerate}[leftmargin=1.6em,itemsep=2pt]
    \item To synthesize a two-dimensional \textbf{PLSQL-FINOPS} taxonomy classifying in-database PL/SQL mechanisms for Big Data processing alongside system-level and financial cost structures \cite{sivarajah2017critical,nickerson2013method}.
    \item To empirically benchmark five procedural modules (M1--M5) against row-by-row and application-tier baselines across $1$--$100$~GB workloads under controlled On-Premise and Google Cloud (GCE + GCS) parity.
    \item To formulate a 3-regime parametric FinOps model comparing Amortized On-Premise CapEx, Neutral Hyperscaler Cloud OpEx (Google Cloud), and Native Cloud / BYOL licensing sensitivity.
    \item To deliver an open reproducible artifact and automated \textbf{PLSQL-FINOPS Decision-Support CLI} enabling enterprise architects to estimate break-even cloud utilization without rewriting legacy business logic.
\end{enumerate}

\section{Two-Dimensional Taxonomy and System Architecture}
Figure~\ref{fig:workflow} and Table~\ref{tab:taxonomy_matrix} detail the proposed framework. Each execution run records a ground-truth kernel telemetry vector $\mathbf{r} = \langle t_{\mathrm{exec}}, u_{\mathrm{CPU}}, M_{\mathrm{PGA}}, I_{\mathrm{IO}}, D_{\mathrm{egress}} \rangle$ sampled from \texttt{V\$MYSTAT}, \texttt{V\$SESSTAT}, and Google Cloud Monitoring across 10 independent cold-cache and warm-cache repetitions.

\input{tables/tab1_taxonomy_matrix.tex}

\section{Parametric On-Premise vs.\ Multi-Regime Cloud Cost Model}
To decouple physical execution telemetry from vendor pricing bias, \textbf{PLSQL-FINOPS} maps the measured resource vector $\mathbf{r}$ into two foundational economic formulations:

\subsection{Amortized On-Premise Cost Model ($C_{\mathrm{On\text{-}Prem}}$)}
On-premise infrastructure represents fixed capital expenditure amortized over accounting lifecycle $L$ (e.g., $L=5$ years, $H_{\mathrm{yr}}=8{,}760$~h), scaled by effective core share $u_{\mathrm{CPU}}/N_{\mathrm{cores}}$ and active thermal power draw $P_{\mathrm{kW}}$:
\begin{equation}
C_{\mathrm{On\text{-}Prem}}(\mathbf{r}) = \left( \frac{C_{\mathrm{HW}} + C_{\mathrm{Lic}}}{L \cdot H_{\mathrm{yr}}} + \frac{C_{\mathrm{Maint}} + C_{\mathrm{Admin}} + C_{\mathrm{Facility}}}{H_{\mathrm{yr}}} \right) \cdot \left( \frac{u_{\mathrm{CPU}}}{N_{\mathrm{cores}}} \right) \cdot t_{\mathrm{exec}} + \left( P_{\mathrm{kW}} \cdot t_{\mathrm{exec}} \cdot R_{\mathrm{elec}} \right)
\end{equation}

\subsection{Public Cloud Consumption FinOps Model ($C_{\mathrm{Cloud}}$)}
Public cloud deployments on Google Compute Engine (GCE) and Google Cloud Storage (GCS) incur elastic compute, provisioned storage/IOPS, and network egress charges under rate card $\mathcal{R}_k \in \{\text{GCP-Hyperscaler},\allowbreak \text{OCI-Native},\allowbreak \text{BYOL-Discounted}\}$:
\begin{equation}
C_{\mathrm{Cloud}}(\mathbf{r}, \mathcal{R}_k) = \left( N_{\mathrm{vCPU}} \cdot R_{\mathrm{compute}}^{(k)} \cdot t_{\mathrm{exec}} \right) + \left( V_{\mathrm{storage}} \cdot R_{\mathrm{storage}}^{(k)} \cdot \Delta t \right) + \left( I_{\mathrm{IO}} \cdot R_{\mathrm{IO}}^{(k)} \right) + \left( D_{\mathrm{egress}} \cdot R_{\mathrm{egress}}^{(k)} \right)
\end{equation}
From Equations~(1)--(2), we derive normalized unit cost ($\mathrm{USD}/10^6\text{ rows}$ and $\mathrm{USD}/\text{GB}$) and solve for the monthly break-even utilization threshold $U_{\mathrm{break\text{-}even}}\%$ via paired Wilcoxon signed-rank tests ($\alpha = 0.05$) with Holm--Bonferroni correction.

\section{Mitigation of Experimental Bias and Practical Adoption}
Executing primary cloud benchmarks on standard Google Compute Engine VMs with Persistent SSD and Google Cloud Storage eliminates proprietary storage-offloading bias while preserving realistic hyperscaler egress economics. Furthermore, enforcing Database Resource Manager CPU caps ($50\%$--$70\%$ batch headroom) ensures that parallel PL/SQL orchestration (M5) remains safe for mixed OLTP--OLAP production environments in brownfield enterprises.

\section{12-Month Grant Execution Plan}
\begin{itemize}[leftmargin=1.5em,itemsep=2pt]
    \item \textbf{Months 1--3 (Phase 1):} Systematic taxonomy synthesis and development of the deterministic TPC-DI/Zipfian/JSON synthetic workload generator ($1$--$100$~GB).
    \item \textbf{Months 4--6 (Phase 2):} Provisioning locked On-Premise and Google Cloud (GCE + GCS) testbeds; implementing Baseline vs.\ M1--M5 PL/SQL modules and \texttt{V\$MYSTAT} telemetry collectors.
    \item \textbf{Months 7--9 (Phase 3):} Executing 10-seed Cold/Warm benchmark campaigns, computing 3-regime FinOps sensitivity models, and deriving Pareto frontiers.
    \item \textbf{Months 10--12 (Phase 4):} Packaging the open-source \texttt{PLSQL-FINOPS Advisor CLI} on GitHub with SHA-256 verification and submitting the Q1 manuscript.
\end{itemize}

\bibliographystyle{unsrt}
\bibliography{references}

\end{document}

'@
Set-Content -Path (Join-Path $ProjectRoot "00_manuscript\main.tex") -Value $mainTex -Encoding UTF8

Push-Location $ProjectRoot
try {
    if (Get-Command python -ErrorAction SilentlyContinue) {
        python tools\generate_fig1_vector.py
    } else {
        Write-Warning "Python not found in PATH; place fig1_plsql_finops_workflow.pdf in 00_manuscript\figures\ before Overleaf upload."
    }

    Write-Host "==> [5/6] Packaging Overleaf ZIP & Computing SHA-256 Manifest..." -ForegroundColor Cyan
    $zipPath = Join-Path $ProjectRoot "PLSQL-FINOPS-Overleaf-Q1.zip"
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    Compress-Archive -Path "00_manuscript\*" -DestinationPath $zipPath -Force

    $manifestLines = @()
    Get-ChildItem -Path "00_manuscript" -Recurse -File | ForEach-Object {
        $h = (Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash
        $rel = $_.FullName.Substring($ProjectRoot.Length + 1)
        $manifestLines += "$h  $rel"
    }
    $zipHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash
    $manifestLines += "$zipHash  PLSQL-FINOPS-Overleaf-Q1.zip"
    Set-Content -Path (Join-Path $ProjectRoot "SHA256-Manifest.txt") -Value ($manifestLines -join "`r`n") -Encoding UTF8
    Write-Host "    Created Overleaf ZIP: $zipPath (SHA-256: $zipHash)" -ForegroundColor Green

    if (-not $SkipGitPush) {
        Write-Host "==> [6/6] Initializing Git & Pushing to $GitRemoteUrl ..." -ForegroundColor Cyan
        if (-not (Test-Path ".git")) {
            git init -b main
        }
        $existingRemote = git remote
        if ($existingRemote -contains "origin") {
            git remote set-url origin $GitRemoteUrl
        } else {
            git remote add origin $GitRemoteUrl
        }
        git add .
        $status = git status --porcelain
        if ($status) {
            git commit -m "feat: initialize PLSQL-FINOPS Q1 research workspace, Overleaf package, and FinOps CLI"
        }
        git branch -M main
        git push -u origin main
        Write-Host "==> Successfully pushed PLSQL-FINOPS to GitHub!" -ForegroundColor Green
    }
} finally {
    Pop-Location
}
