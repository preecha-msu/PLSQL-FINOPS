# PLSQL-FINOPS
**A Two-Dimensional Taxonomy and Empirical Cost-Performance Benchmark of In-Database Big Data Processing Across On-Premise and Google Cloud Infrastructures**

- **Principal Investigator:** Preecha Noiumkar (Department of Information Technology, Faculty of Informatics, Mahasarakham University)
- **Target Q1 Journal:** *IEEE Transactions on Cloud Computing* (IEEE Computer Society, ISSN: 2168-7161 — Hybrid $0 APC)
- **Repository:** https://github.com/preecha-msu/PLSQL-FINOPS

## Directory Architecture (Q1 Reproducible Artifact)
- `00_manuscript/` : Overleaf-ready `IEEEtran` (`compsoc`) LaTeX source (`main.tex`, `references.bib`, `figures/`, `tables/`)
- `01_workloads/` : Deterministic synthetic dataset generators (1M-100M rows; Uniform & Zipfian skew; Nested JSON 5-50 GB; Dirty/PII records)
- `02_plsql_taxonomy/` : Baseline vs. PL/SQL implementations across Modules M1-M5
- `03_testbed_infra/` : Locked vCPU/RAM/SSD parity configurations for On-Premise Linux & Google Cloud (GCE + GCS)
- `04_telemetry_finops/` : `V$MYSTAT` / `V$SESSTAT` kernel profilers and 3-Regime Parametric FinOps equations
- `05_advisor_cli/` : Practical decision-support calculator (`plsql_finops_advisor.py`) for enterprise cloud migration
- `06_experiments_results/` : 10-seed raw CSV telemetry, Wilcoxon statistical audits, and Vector PDF plots