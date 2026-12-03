# ==============================================================================
# PLSQL-FINOPS (v2 - Bug-Free): Auto-Drive Workspace Builder, Overleaf ZIP & Git
# Fixes: (1) Single-quoted @'...'@ strings (fixes ${v:.5f} drive 'v:' error)
#        (2) Auto-detects D:\, E:\, or User Documents if drive D: is absent
#        (3) Embeds pre-compiled Vector PDF Figure 1 (no matplotlib required)
# ==============================================================================
param(
    [string]$ProjectRoot = "",
    [string]$GitRemoteUrl = "https://github.com/preecha-msu/PLSQL-FINOPS.git",
    [switch]$SkipGitPush
)

$ErrorActionPreference = "Stop"

# 1. Smart Drive & Path Resolution
if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
    if (Test-Path "D:\") {
        $ProjectRoot = "D:\Research\PLSQL-FINOPS"
    } elseif (Test-Path "E:\") {
        $ProjectRoot = "E:\Research\PLSQL-FINOPS"
    } else {
        $ProjectRoot = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "Research\PLSQL-FINOPS"
    }
}

Write-Host "==> [1/6] Creating PLSQL-FINOPS Folders at: $ProjectRoot" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $ProjectRoot | Out-Null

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

foreach ($d in $dirs) {
    $fullDir = Join-Path $ProjectRoot $d
    New-Item -ItemType Directory -Force -Path $fullDir | Out-Null
    $keepFile = Join-Path $fullDir ".gitkeep"
    if (-not (Test-Path $keepFile)) {
        [System.IO.File]::WriteAllText($keepFile, "", [System.Text.UTF8Encoding]::new($false))
    }
}

function Write-Utf8NoBom([string]$RelPath, [string]$TextContent) {
    $target = Join-Path $ProjectRoot $RelPath
    $parent = Split-Path -Parent $target
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [System.IO.File]::WriteAllText($target, $TextContent, [System.Text.UTF8Encoding]::new($false))
}

Write-Host "==> [2/6] Writing Project Metadata, Configs & Checklist..." -ForegroundColor Cyan

Write-Utf8NoBom ".gitignore" @'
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

'@

Write-Utf8NoBom "README.md" @'
# PLSQL-FINOPS
**A Two-Dimensional Taxonomy and Empirical Cost-Performance Benchmark of In-Database Big Data Processing Across On-Premise and Google Cloud Infrastructures**

- **Principal Investigator:** Preecha Noiumkar (Department of Information Technology, Faculty of Informatics, Mahasarakham University)
- **Repository:** https://github.com/preecha-msu/PLSQL-FINOPS

## Directory Architecture (Q1 Reproducible Artifact)
- `00_manuscript/` : Overleaf-ready LaTeX source (`main.tex`, `references.bib`, `figures/`, `tables/`)
- `01_workloads/` : Deterministic synthetic dataset generators (1M-100M rows; Uniform & Zipfian skew; Nested JSON 5-50 GB; Dirty/PII records)
- `02_plsql_taxonomy/` : Baseline vs. PL/SQL implementations across Modules M1-M5
- `03_testbed_infra/` : Locked vCPU/RAM/SSD parity configurations for On-Premise Linux & Google Cloud (GCE + GCS)
- `04_telemetry_finops/` : `V$MYSTAT` / `V$SESSTAT` kernel profilers and 3-Regime Parametric FinOps equations
- `05_advisor_cli/` : Practical decision-support calculator (`plsql_finops_advisor.py`) for enterprise cloud migration
- `06_experiments_results/` : 10-seed raw CSV telemetry, Wilcoxon statistical audits, and Vector PDF plots

'@

Write-Utf8NoBom "WORKFLOW_CHECKLIST.md" @'
# PLSQL-FINOPS Master Research & Grant Execution Checklist

- [x] **Phase 0: Workspace & Overleaf Initialization**
  - [x] Directory structure (`00_manuscript` to `06_experiments_results`)
  - [x] Unified Publication Style Figure 1 (`fig1_plsql_finops_workflow.pdf`)
  - [x] Overleaf compilable archive (`PLSQL-FINOPS-Overleaf-Q1.zip`) & SHA-256 manifest
- [ ] **Phase 1: Workload & Synthetic Data Pipeline (Months 1-3)**
  - [ ] Generate structured TPC-DI/TPC-H fact tables (`SF = 1, 10, 100 GB`)
  - [ ] Generate Uniform vs. Zipfian (80/20) skewed distributions
  - [ ] Generate Nested JSON logs (`5-50 GB`) on Google Cloud Storage (GCS)
  - [ ] Inject 5% and 15% dirty records + PII columns
- [ ] **Phase 2: Unbiased Parity Testbeds & M1-M5 Implementation (Months 4-6)**
  - [ ] Lock vCPU, RAM, NVMe/SSD parity on On-Premise Server and Google Compute Engine (GCE)
  - [ ] Implement Cold/Warm Buffer Cache flush gate & Resource Manager 60% CPU cap
  - [ ] Implement M1 (`BULK COLLECT`/`FORALL`), M2 (Data Gravity), M3 (GCS External Table + JSON), M4 (`DBMS_ERRLOG` + Redaction), M5 (`DBMS_PARALLEL_EXECUTE`)
- [ ] **Phase 3: 10-Run Telemetry & 3-Regime FinOps Audit (Months 7-9)**
  - [ ] Execute 10-run Cold & Warm campaigns collecting `V$MYSTAT` and GCP Monitoring metrics
  - [ ] Evaluate 3-Regime FinOps models (On-Prem CapEx, GCP OpEx, OCI/BYOL Sensitivity)
  - [ ] Run paired Wilcoxon signed-rank tests (`p < 0.05`) & Break-Even Utilization solver
- [ ] **Phase 4: Decision-Support Release & Q1 Submission (Months 10-12)**
  - [ ] Finalize `PLSQL-FINOPS Advisor CLI` with enterprise discount parameterization
  - [ ] Compile final Q1 manuscript, verify SHA-256 hashes, and push artifact to GitHub

'@

Write-Utf8NoBom "configs\finops_rate_cards.yaml" @'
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

'@

Write-Host "==> [3/6] Writing V`$MYSTAT SQL Collector & Advisor CLI..." -ForegroundColor Cyan

Write-Utf8NoBom "04_telemetry_finops\sql_mystat_collectors\init_telemetry_schema.sql" @'
-- =============================================================================
-- PLSQL-FINOPS Kernel Telemetry Collector (V$MYSTAT + PGA + CPU/Elapsed Time)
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

'@

Write-Utf8NoBom "05_advisor_cli\plsql_finops_advisor.py" @'
#!/usr/bin/env python3
"""PLSQL-FINOPS Practical Decision-Support CLI Calculator."""
import argparse

def compute_costs(rows_millions, exec_sec, cpu_cores_used, egress_gb, discount_pct=0.0):
    t_hr = exec_sec / 3600.0
    disc = 1.0 - (discount_pct / 100.0)
    hourly_hw_maint = ((14500.0 / (5 * 8760)) + (4800.0 / 8760)) * (cpu_cores_used / 8.0)
    power_cost = 0.45 * t_hr * 0.12
    c_onprem = (hourly_hw_maint * t_hr) + power_cost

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
        print("  {:<24s}: ${:.5f}".format(k, v))

'@

Write-Host "==> [4/6] Writing Overleaf LaTeX Files & Pre-Compiled Vector Figure 1 PDF..." -ForegroundColor Cyan

Write-Utf8NoBom "00_manuscript\main.tex" @'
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

Write-Utf8NoBom "00_manuscript\references.bib" @'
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

Write-Utf8NoBom "00_manuscript\tables\tab1_taxonomy_matrix.tex" @'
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

$figB64 = @'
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M9TkhkdTkQuPC+shZv5xxYUm1DaPdaOvUcbODLaz4M9+p7+Xq+WoyDq3u+y7vb7pdi7PCmVuZHN0cmVhbQplbmRvYmoKMTUgMCBvYmoKPDwgL1R5cGUgL0ZvbnQgL0Jhc2VGb250IC9FVklDQU8rRGVqYVZ1U2Fucy1Cb2xkIC9GaXJzdENoYXIgMAovTGFzdENoYXIgMjU1IC9Gb250RGVzY3JpcHRvciAxNCAwIFIgL1N1YnR5cGUgL1R5cGUzCi9OYW1lIC9FVklDQU8rRGVqYVZ1U2Fucy1Cb2xkIC9Gb250QkJveCBbIC0xMDcwIC00MTYgMTk3NiAxMTc1IF0KL0ZvbnRNYXRyaXggWyAwLjAwMSAwIDAgMC4wMDEgMCAwIF0gL0NoYXJQcm9jcyAxNiAwIFIKL0VuY29kaW5nIDw8IC9UeXBlIC9FbmNvZGluZwovRGlmZmVyZW5jZXMgWyAzMiAvc3BhY2UgMzggL2FtcGVyc2FuZCA0MCAvcGFyZW5sZWZ0IC9wYXJlbnJpZ2h0IDQ1IC9oeXBoZW4gL3BlcmlvZAovc2xhc2ggNDkgL29uZSAvdHdvIC90aHJlZSAvZm91ciAvZml2ZSA1OCAvY29sb24gNjUgL0EgNjcgL0MgL0QgL0UgL0YgL0cgL0gKL0kgNzUgL0sgL0wgL00gL04gL08gL1AgL1EgL1IgL1MgL1QgODcgL1cgL1ggL1kgOTcgL2EgOTkgL2MgL2QgL2UgL2YgL2cgMTA1Ci9pIDEwNyAvayAvbCAvbSAvbiAvbyAvcCAxMTQgL3IgL3MgMTE3IC91IC92IC93IC94IC95IF0KPj4KL1dpZHRocyAxMyAwIFIgPj4KZW5kb2JqCjE0IDAgb2JqCjw8IC9UeXBlIC9Gb250RGVzY3JpcHRvciAvRm9udE5hbWUgL0VWSUNBTytEZWphVnVTYW5zLUJvbGQgL0ZsYWdzIDMyCi9Gb250QkJveCBbIC0xMDcwIC00MTYgMTk3NiAxMTc1IF0gL0FzY2VudCA5MjkgL0Rlc2NlbnQgLTIzNiAvQ2FwSGVpZ2h0IDAKL1hIZWlnaHQgMCAvSXRhbGljQW5nbGUgMCAvU3RlbVYgMCAvTWF4V2lkdGggMTQ0MCA+PgplbmRvYmoKMTMgMCBvYmoKWyA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMAo2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDYwMCA2MDAgNjAwIDM0OCA0NTYgNTIxIDgzOCA2OTYKMTAwMiA4NzIgMzA2IDQ1NyA0NTcgNTIzIDgzOCAzODAgNDE1IDM4MCAzNjUgNjk2IDY5NiA2OTYgNjk2IDY5NiA2OTYgNjk2CjY5NiA2OTYgNjk2IDQwMCA0MDAgODM4IDgzOCA4MzggNTgwIDEwMDAgNzc0IDc2MiA3MzQgODMwIDY4MyA2ODMgODIxIDgzNwozNzIgMzcyIDc3NSA2MzcgOTk1IDgzNyA4NTAgNzMzIDg1MCA3NzAgNzIwIDY4MiA4MTIgNzc0IDExMDMgNzcxIDcyNCA3MjUKNDU3IDM2NSA0NTcgODM4IDUwMCA1MDAgNjc1IDcxNiA1OTMgNzE2IDY3OCA0MzUgNzE2IDcxMiAzNDMgMzQzIDY2NSAzNDMKMTA0MiA3MTIgNjg3IDcxNiA3MTYgNDkzIDU5NSA0NzggNzEyIDY1MiA5MjQgNjQ1IDY1MiA1ODIgNzEyIDM2NSA3MTIgODM4CjYwMCA2OTYgNjAwIDM4MCA0MzUgNjU3IDEwMDAgNTAwIDUwMCA1MDAgMTQ0MCA3MjAgNDEyIDExNjcgNjAwIDcyNSA2MDAgNjAwCjM4MCAzODAgNjU3IDY1NyA2MzkgNTAwIDEwMDAgNTAwIDEwMDAgNTk1IDQxMiAxMDk0IDYwMCA1ODIgNzI0IDM0OCA0NTYgNjk2CjY5NiA2MzYgNjk2IDM2NSA1MDAgNTAwIDEwMDAgNTY0IDY0NiA4MzggNDE1IDEwMDAgNTAwIDUwMCA4MzggNDM4IDQzOCA1MDAKNzM2IDYzNiAzODAgNTAwIDQzOCA1NjQgNjQ2IDEwMzUgMTAzNSAxMDM1IDU4MCA3NzQgNzc0IDc3NCA3NzQgNzc0IDc3NCAxMDg1CjczNCA2ODMgNjgzIDY4MyA2ODMgMzcyIDM3MiAzNzIgMzcyIDgzOCA4MzcgODUwIDg1MCA4NTAgODUwIDg1MCA4MzggODUwIDgxMgo4MTIgODEyIDgxMiA3MjQgNzM4IDcxOSA2NzUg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L0wgL00gL04gL08gL1AgL1EgL1IgL1MgL1QgL1UgL1YgL1cgL1ggL1kgL1ogOTUgL3VuZGVyc2NvcmUgOTcgL2EgL2IKL2MgL2QgL2UgL2YgL2cgL2ggL2kgMTA3IC9rIC9sIC9tIC9uIC9vIC9wIDExNCAvciAvcyAvdCAvdSAvdiAvdyAveCAveSAvegoxMjQgL2JhciBdCj4+Ci9XaWR0aHMgNzEgMCBSID4+CmVuZG9iago3MiAwIG9iago8PCAvVHlwZSAvRm9udERlc2NyaXB0b3IgL0ZvbnROYW1lIC9DUUhMTEQrR29vZ2xlU2Fucy1SZWd1bGFyIC9GbGFncyAzMgovRm9udEJCb3ggWyAtMzY1IC0yNTMgMzI4NCA5NTkgXSAvQXNjZW50IDk2NiAvRGVzY2VudCAtMzA2IC9DYXBIZWlnaHQgMAovWEhlaWdodCAwIC9JdGFsaWNBbmdsZSAwIC9TdGVtViAwIC9NYXhXaWR0aCAxMTY1ID4+CmVuZG9iago3MSAwIG9iagpbIDU4MCA1ODAgMCA1ODAgNTgwIDU4MCA1ODAgNTgwIDU4MCAwIDU4MCA1ODAgNTgwIDAgNTgwIDU4MCA1ODAgNTgwIDU4MAo1ODAgNTgwIDU4MCA1ODAgNTgwIDU4MCA1ODAgNTgwIDU4MCA1ODAgNTgwIDU4MCA1ODAgMjMyIDIzOCAzMjMgNjQxIDU0MiA4MjcKNjI4IDE4MCAzMjMgMzIzIDQyNyA1NTggMjQxIDQ0MSAyMzggMzAwIDY0NSAzODAgNTI2IDUzNSA1OTMgNTYzIDU1NyA1MjkgNTUxCjU1NyAyMzggMjQ2IDQ5NyA1NjggNDk3IDUwNCA4ODQgNjcwIDYwNiA3NDEgNzAzIDU1MSA1MzEgODEzIDY5OCAyNDUgNTMwIDYyNgo1MDkgODY2IDcwOCA4MjQgNTc2IDgyNCA1ODYgNTYyIDUzOCA2NTMgNjMxIDk0NCA2MzEgNTk1IDU3MiAzMTggMzAwIDMxOCA0NjUKNDc2IDM5NyA1MzEgNjAyIDU0NiA2MDIgNTYzIDM3OSA1OTcgNTY0IDIyNiAyMjYgNTA1IDIxMSA4NzYgNTYxIDU5NiA1OTggNTk4CjM3NSA0NzMgMzY2IDU2MSA1MTQgNzc3IDQ4NyA1MTYgNDg3IDMxMyAyMzcgMzEzIDUzNiA1ODAgNjM2IDU4MCAyMjQgNTc1IDM5Mgo2OTggNDM1IDQzNSAzOTUgMTEwOCA1NjIgMzQ4IDExNjUgNTgwIDU3MiA1ODAgNTgwIDIyNCAyMjQgMzkyIDM5MiAzODEgNjAwCjkwMCAzOTggNDk5IDQ3MyAzNDggMTAwMyA1ODAgNDg3IDU5NSAyMzIgMjM4IDUzMSA1MjUgNjExIDU3MiAyMzcgNTQ2IDM5Mgo1MzAgNDc0IDU0OCA1NzMgNDQxIDUzMCAzOTkgMzIzIDU0NCAzMDIgMzIyIDM5NyA1NjEgNjE0IDE4MyA0MDMgMjM5IDUxNSA1NDgKNzMyIDc3NCA4MjUgNDk0IDY3MCA2NzAgNjcwIDY3MCA2NzAgNjY5IDk2MCA3NDEgNTUxIDU1MSA1NTEgNTUxIDI0NSAyNDUgMjQ1CjI0NSA3MzIgNzA4IDgyNCA4MjQgODI0IDgyNCA4MjQgNTQ2IDgyNSA2NTMgNjUzIDY1MyA2NTMgNTk1IDU3NiA1NzEgNTMxIDUzMQo1MzEgNTMxIDUzMSA1MzEgOTE5IDU0NiA1NjMgNTYzIDU2MyA1NjMgMjI3IDIyNyAyMjcgMjI2IDU4OCA1NjEgNTk2IDU5NiA1OTYKNTk2IDU5NiA1NDQgNTk2IDU2MSA1NjEgNTYxIDU2MSA1MTYgNTk5IDUxNiBdCmVuZG9iago3NCAwIG9iago8PCAvQSA3NSAwIFIgL0IgNzYgMCBSIC9DIDc3IDAgUiAvRCA3OCAwIFIgL0UgNzkgMCBSIC9GIDgwIDAgUiAvRyA4MSAwIFIKL0ggODIgMCBSIC9JIDgzIDAgUiAvSiA4NCAwIFIgL0sgODUgMCBSIC9MIDg2IDAgUiAvTSA4NyAwIFIgL04gODggMCBSCi9PIDg5IDAgUiAvUCA5MCAwIFIgL1EgOTEgMCBSIC9SIDkyIDAgUiAvUyA5MyAwIFIgL1QgOTQgMCBSIC9VIDk1IDAgUgovViA5NiAwIFIgL1cgOTcgMCBSIC9YIDk4IDAgUiAvWSA5OSAwIFIgL1ogMTAwIDAgUiAvYSAxMDEgMCBSCi9hbXBlcnNhbmQgMTAyIDAgUiAvYiAxMDMgMCBSIC9iYXIgMTA0IDAgUiAvYyAxMDUgMCBSIC9jb2xvbiAxMDYgMCBSCi9jb21tYSAxMDcgMCBSIC9kIDEwOCAwIFIgL2RvbGxhciAxMDkgMCBSIC9lIDExMCAwIFIgL2VpZ2h0IDExMSAwIFIKL2VxdWFsIDExMiAwIFIgL2YgMTEzIDAgUiAvZml2ZSAxMTQgMCBSIC9mb3VyIDExNSAwIFIgL2cgMTE2IDAgUgovZ3JlYXRlciAxMTcgMCBSIC9oIDExOCAwIFIgL2h5cGhlbiAxMTkgMCBSIC9pIDEyMCAwIFIgL2sgMTIxIDAgUgovbCAxMjIgMCBSIC9sZXNzIDEyMyAwIFIgL20gMTI0IDAgUiAvbiAxMjUgMCBSIC9vIDEyNiAwIFIgL29uZSAxMjcgMCBSCi9wIDEyOCAwIFIgL3BhcmVubGVmdCAxMjkgMCBSIC9wYXJlbnJpZ2h0IDEzMCAwIFIgL3BlcmNlbnQgMTMxIDAgUgovcGVyaW9kIDEzMiAwIFIgL3BsdXMgMTMzIDAgUiAvciAxMzQgMCBSIC9zIDEzNSAwIFIgL3NpeCAxMzYgMCBSCi9zbGFzaCAxMzcgMCBSIC9zcGFjZSAxMzggMCBSIC90IDEzOSAwIFIgL3RocmVlIDE0MCAwIFIgL3R3byAxNDEgMCBSCi91IDE0MiAwIFIgL3VuZGVyc2NvcmUgMTQzIDAgUiAvdiAxNDQgMCBSIC93IDE0NSAwIFIgL3ggMTQ2IDAgUiAveSAxNDcgMCBSCi96IDE0OCAwIFIgL3plcm8gMTQ5IDAgUiA+PgplbmRvYmoKMyAwIG9iago8PCAvRjEgMTUgMCBSIC9GMiA3MyAwIFIgPj4KZW5kb2JqCjQgMCBvYmoKPDwgPj4KZW5kb2JqCjUgMCBvYmoKPDwgPj4KZW5kb2JqCjYgMCBvYmoKPDwgPj4KZW5kb2JqCjcgMCBvYmoKPDwgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFsgMTEgMCBSIF0gL0NvdW50IDEgPj4KZW5kb2JqCjE1MCAwIG9iago8PCAvQ3JlYXRvciAoTWF0cGxvdGxpYiB2My42LjAsIGh0dHBzOi8vbWF0cGxvdGxpYi5vcmcpCi9Qcm9kdWNlciAoTWF0cGxvdGxpYiBwZGYgYmFja2VuZCB2My42LjApIC9DcmVhdGlvbkRhdGUgKEQ6MjAyNjEyMDMxMTUwMTNaKQo+PgplbmRvYmoKeHJlZgowIDE1MQowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMTYgMDAwMDAgbiAKMDAwMDA0Mzg5NyAwMDAwMCBuIAowMDAwMDQzNzcwIDAwMDAwIG4gCjAwMDAwNDM4MTMgMDAwMDAgbiAKMDAwMDA0MzgzNCAwMDAwMCBuIAowMDAwMDQzODU1IDAwMDAwIG4gCjAwMDAwNDM4NzYgMDAwMDAgbiAKMDAwMDAwMDA2NSAwMDAwMCBuIAowMDAwMDAwMzMzIDAwMDAwIG4gCjAwMDAwMDY0MDcgMDAwMDAgbiAKMDAwMDAwMDIwOCAwMDAwMCBuIAowMDAwMDA2Mzg2IDAwMDAwIG4gCjAwMDAwMTk3NzMgMDAwMDAgbiAKMDAwMDAxOTU2MSAwMDAwMCBuIAowMDAwMDE4OTY5IDAwMDAwIG4gCjAwMDAwMjA4MzQgMDAwMDAgbiAKMDAwMDAwNjQyNyAwMDAwMCBuIAowMDAwMDA2NTkwIDAwMDAwIG4gCjAwMDAwMDY4OTUgMDAwMDAgbiAKMDAwMDAwNzE4MSAwMDAwMCBuIAowMDAwMDA3MzM2IDAwMDAwIG4gCjAwMDAwMDc0ODIgMDAwMDAgbiAKMDAwMDAwNzgxMCAwMDAwMCBuIAowMDAwMDA3OTYxIDAwMDAwIG4gCjAwMDAwMDgwODMgMDAwMDAgbiAKMDAwMDAwODIzOSAwMDAwMCBuIAowMDAwMDA4MzczIDAwMDAwIG4gCjAwMDAwMDg1MzUgMDAwMDAgbiAKMDAwMDAwODY4MyAwMDAwMCBuIAowMDAwMDA4OTcwIDAwMDAwIG4gCjAwMDAwMDkyMDggMDAwMDAgbiAKMDAwMDAwOTUyNyAwMDAwMCBuIAowMDAwMDA5ODMxIDAwMDAwIG4gCjAwMDAwMTAyNDcgMDAwMDAgbiAKMDAwMDAxMDM4MiAwMDAwMCBuIAowMDAwMDEwNTQ4IDAwMDAwIG4gCjAwMDAwMTA3MTEgMDAwMDAgbiAKMDAwMDAxMDg2MyAwMDAwMCBuIAowMDAwMDExMjUyIDAwMDAwIG4gCjAwMDAwMTE3MjkgMDAwMDAgbiAKMDAwMDAxMjAzOSAwMDAwMCBuIAowMDAwMDEyMTgyIDAwMDAwIG4gCjAwMDAwMTI0OTMgMDAwMDAgbiAKMDAwMDAxMjgxNyAwMDAwMCBuIAowMDAwMDEzMDI2IDAwMDAwIG4gCjAwMDAwMTMzNTMgMDAwMDAgbiAKMDAwMDAxMzUyMCAwMDAwMCBuIAowMDAwMDEzOTM2IDAwMDAwIG4gCjAwMDAwMTQwNjQgMDAwMDAgbiAKMDAwMDAxNDIxMCAwMDAwMCBuIAowMDAwMDE0MzY0IDAwMDAwIG4gCjAwMDAwMTQ0ODYgMDAwMDAgbiAKMDAwMDAxNDg0MCAwMDAwMCBuIAowMDAwMDE1MTAzIDAwMDAwIG4gCjAwMDAwMTUzODkgMDAwMDAgbiAKMDAwMDAxNTU0NSAwMDAwMCBuIAowMDAwMDE1ODU5IDAwMDAwIG4gCjAwMDAwMTYwODUgMDAwMDAgbiAKMDAwMDAxNjMwOSAwMDAwMCBuIAowMDAwMDE2NDMzIDAwMDAwIG4gCjAwMDAwMTY2NjQgMDAwMDAgbiAKMDAwMDAxNzA4MyAwMDAwMCBuIAowMDAwMDE3MjEwIDAwMDAwIG4gCjAwMDAwMTczMDAgMDAwMDAgbiAKMDAwMDAxNzcyNCAwMDAwMCBuIAowMDAwMDE4MDA4IDAwMDAwIG4gCjAwMDAwMTgyODUgMDAwMDAgbiAKMDAwMDAxODQzMSAwMDAwMCBuIAowMDAwMDE4NTk2IDAwMDAwIG4gCjAwMDAwMTg3NTcgMDAwMDAgbiAKMDAwMDA0MTc5NSAwMDAwMCBuIAowMDAwMDQxNTgyIDAwMDAwIG4gCjAwMDAwNDA4ODIgMDAwMDAgbiAKMDAwMDA0MjgzNiAwMDAwMCBuIAowMDAwMDIxNDU3IDAwMDAwIG4gCjAwMDAwMjE2MzEgMDAwMDAgbiAKMDAwMDAyMjA0NSAwMDAwMCBuIAowMDAwMDIyMzg3IDAwMDAwIG4gCjAwMDAwMjI2NDQgMDAwMDAgbiAKMDAwMDAyMjc5NyAwMDAwMCBuIAowMDAwMDIyOTQzIDAwMDAwIG4gCjAwMDAwMjMzNDYgMDAwMDAgbiAKMDAwMDAyMzQ5NyAwMDAwMCBuIAowMDAwMDIzNjIwIDAwMDAwIG4gCjAwMDAwMjM4NDggMDAwMDAgbiAKMDAwMDAyNDAxNSAwMDAwMCBuIAowMDAwMDI0MTQ4IDAwMDAwIG4gCjAwMDAwMjQzMjIgMDAwMDAgbiAKMDAwMDAyNDQ4MyAwMDAwMCBuIAowMDAwMDI0ODUzIDAwMDAwIG4gCjAwMDAwMjUxMzcgMDAwMDAgbiAKMDAwMDAyNTU0OCAwMDAwMCBuIAowMDAwMDI1ODYxIDAwMDAwIG4gCjAwMDAwMjYzMjkgMDAwMDAgbiAKMDAwMDAyNjQ3MCAwMDAwMCBuIAowMDAwMDI2NzIyIDAwMDAwIG4gCjAwMDAwMjY4NzggMDAwMDAgbiAKMDAwMDAyNzA2OSAwMDAwMCBuIAowMDAwMDI3MjM2IDAwMDAwIG4gCjAwMDAwMjczODkgMDAwMDAgbiAKMDAwMDAyNzU0MSAwMDAwMCBuIAowMDAwMDI3OTc5IDAwMDAwIG4gCjAwMDAwMjg0MTUgMDAwMDAgbiAKMDAwMDAyODgwMSAwMDAwMCBuIAowMDAwMDI4OTMxIDAwMDAwIG4gCjAwMDAwMjkyODEgMDAwMDAgbiAKMDAwMDAyOTU1NSAwMDAwMCBuIAowMDAwMDI5NzcyIDAwMDAwIG4gCjAwMDAwMzAxNjIgMDAwMDAgbiAKMDAwMDAzMDYzNyAwMDAwMCBuIAowMDAwMDMxMDE3IDAwMDAwIG4gCjAwMDAwMzE1MzcgMDAwMDAgbiAKMDAwMDAzMTY4MiAwMDAwMCBuIAowMDAwMDMxOTMwIDAwMDAwIG4gCjAwMDAwMzIyOTMgMDAwMDAgbiAKMDAwMDAzMjQ2MSAwMDAwMCBuIAowMDAwMDMyOTQ5IDAwMDAwIG4gCjAwMDAwMzMxMDEgMDAwMDAgbiAKMDAwMDAzMzM2MyAwMDAwMCBuIAowMDAwMDMzNDkyIDAwMDAwIG4gCjAwMDAwMzM3MTAgMDAwMDAgbiAKMDAwMDAzMzg3NSAwMDAwMCBuIAowMDAwMDMzOTk5IDAwMDAwIG4gCjAwMDAwMzQxNDggMDAwMDAgbiAKMDAwMDAzNDUwNyAwMDAwMCBuIAowMDAwMDM0NzY1IDAwMDAwIG4gCjAwMDAwMzUxMzMgMDAwMDAgbiAKMDAwMDAzNTI4MCAwMDAwMCBuIAowMDAwMDM1NjcwIDAwMDAwIG4gCjAwMDAwMzU4OTUgMDAwMDAgbiAKMDAwMDAzNjEyMCAwMDAwMCBuIAowMDAwMDM2Njg3IDAwMDAwIG4gCjAwMDAwMzY4ODQgMDAwMDAgbiAKMDAwMDAzNzAzOCAwMDAwMCBuIAowMDAwMDM3MjY2IDAwMDAwIG4gCjAwMDAwMzc2ODkgMDAwMDAgbiAKMDAwMDAzODA4OSAwMDAwMCBuIAowMDAwMDM4MjEzIDAwMDAwIG4gCjAwMDAwMzgzMTIgMDAwMDAgbiAKMDAwMDAzODU1OCAwMDAwMCBuIAowMDAwMDM5MDM1IDAwMDAwIG4gCjAwMDAwMzkzNTQgMDAwMDAgbiAKMDAwMDAzOTYwOSAwMDAwMCBuIAowMDAwMDM5NzMzIDAwMDAwIG4gCjAwMDAwMzk4NzQgMDAwMDAgbiAKMDAwMDA0MDAzOSAwMDAwMCBuIAowMDAwMDQwMjAyIDAwMDAwIG4gCjAwMDAwNDAzNTUgMDAwMDAgbiAKMDAwMDA0MDUwNyAwMDAwMCBuIAowMDAwMDQzOTU3IDAwMDAwIG4gCnRyYWlsZXIKPDwgL1NpemUgMTUxIC9Sb290IDEgMCBSIC9JbmZvIDE1MCAwIFIgPj4Kc3RhcnR4cmVmCjQ0MTA5CiUlRU9GCg==
'@
$figBytes = [System.Convert]::FromBase64String(($figB64 -replace "\s+", ""))
$figTarget = Join-Path $ProjectRoot "00_manuscript\figures\fig1_plsql_finops_workflow.pdf"
[System.IO.File]::WriteAllBytes($figTarget, $figBytes)

Write-Host "==> [5/6] Building PLSQL-FINOPS-Overleaf-Q1.zip & SHA-256 Manifest..." -ForegroundColor Cyan
$zipPath = Join-Path $ProjectRoot "PLSQL-FINOPS-Overleaf-Q1.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipArchive = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    $msRoot = Join-Path $ProjectRoot "00_manuscript"
    Get-ChildItem -Path $msRoot -Recurse -File | Where-Object { $_.Name -ne ".gitkeep" } | ForEach-Object {
        $relEntry = $_.FullName.Substring($msRoot.Length + 1).Replace("\", "/")
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zipArchive, $_.FullName, $relEntry) | Out-Null
    }
} finally {
    $zipArchive.Dispose()
}

$manifestLines = @()
Get-ChildItem -Path (Join-Path $ProjectRoot "00_manuscript") -Recurse -File | Where-Object { $_.Name -ne ".gitkeep" } | ForEach-Object {
    $h = (Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash
    $rel = $_.FullName.Substring($ProjectRoot.Length + 1).Replace("\", "/")
    $manifestLines += "$h  $rel"
}
$zipHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash
$manifestLines += "$zipHash  PLSQL-FINOPS-Overleaf-Q1.zip"
Write-Utf8NoBom "SHA256-Manifest.txt" ($manifestLines -join "`r`n")

Write-Host "    [OK] Workspace & Overleaf ZIP ready at: $ProjectRoot" -ForegroundColor Green
Get-ChildItem -Path $ProjectRoot | Select-Object Mode, Name

if (-not $SkipGitPush) {
    Write-Host "==> [6/6] Syncing Workspace to GitHub ($GitRemoteUrl)..." -ForegroundColor Cyan
    Push-Location $ProjectRoot
    try {
        if (-not (Test-Path ".git")) { git init -b main }
        $remotes = @(git remote)
        if ($remotes -contains "origin") {
            git remote set-url origin $GitRemoteUrl
        } else {
            git remote add origin $GitRemoteUrl
        }
        git add .
        $st = git status --porcelain
        if ($st) {
            git commit -m "feat: initialize PLSQL-FINOPS Q1 research workspace, Overleaf package, and FinOps CLI"
        }
        git branch -M main
        git push -u origin main
        Write-Host "==> [OK] Successfully pushed to GitHub!" -ForegroundColor Green
    } catch {
        Write-Warning "All folders and ZIP were created successfully at $ProjectRoot, but git push encountered an issue: $($_.Exception.Message)"
        Write-Host "Make sure https://github.com/preecha-msu/PLSQL-FINOPS exists on GitHub, then run: cd '$ProjectRoot'; git push -u origin main" -ForegroundColor Yellow
    } finally {
        Pop-Location
    }
}
