# PLSQL-FINOPS: Multi-Scale In-Database Big Data & Cloud FinOps Benchmark

Official reproducibility artifact for **PLSQL-FINOPS: A Two-Dimensional Taxonomy and Multi-Scale Cost-Performance Benchmark of In-Database Big Data Processing Across On-Premise and Cloud Infrastructures** (*IEEE Transactions on Cloud Computing*).

- **Principal Investigator:** Preecha Noiumkar (Department of Information Technology, Faculty of Informatics, Mahasarakham University, Thailand)
- **Total Verified Executions:** **2,305 isolated real runs** spanning five orders of magnitude (**1,000 to 100,000,000 rows**; 32.56 GB BIGFILE footprint + 25M nested JSON documents)

## Repository Architecture

| Directory / File | Description |
| :--- | :--- |
| 00_manuscript/ | IEEEtran (compsoc) LaTeX source (main.tex, references.bib), Tables 1-7, and vector Figures 1-5 |
| 01_workloads/ | Deterministic Cartesian/Zipfian data generator up to 100M rows + 25M JSON events |
| 02_plsql_taxonomy/ | Baseline vs. In-Database PL/SQL packages across Modules M1-M5 |
| 03_testbed_infra/ | Terraform IaC for unlocked Google Cloud GCE n2-standard-8 + pd-ssd + gcsfuse GCS |
| 04_telemetry_finops/ | Session-isolated V$MYSTAT and DBMS_SCHEDULER worker CPU telemetry collectors |
| 05_advisor_cli/ | Parametric 3-regime FinOps & break-even decision-support CLI (plsql_finops_advisor.py) |
| 06_experiments_results/ | Raw kernel telemetry CSVs, execution logs, and statistical summaries for all 2,305 runs |
| configs/ | 3-regime FinOps rate cards (On-Premise, Google Cloud GCP, OCI-Native) |
| tools/ | Reproducible ultra-scale runner and non-parametric statistical pipelines |
| SHA256-Manifest.txt | Cryptographic SHA-256 audit manifest of all tracked artifacts |

## Empirical Campaigns Summary (2,305 Real Runs)

1. **Pilot Cold vs. Warm Baseline (260 runs):** 200K rows (13 variants x Cold/Warm x 10 repetitions).
2. **Multi-Scale, Sensitivity & CPU Caging (1,040 runs):** S in {1..1000} (1K-1M rows), S=1500 crossover, Uniform vs. Zipfian skew, 15% dirty rate, Shared Pool hard-parse check, and 60% CDB Instance Caging.
3. **Live Google Cloud Calibration (930 runs):** GCE n2-standard-8 (8 vCPUs, 32 GB RAM, 500 GB pd-ssd) + regional GCS via gcsfuse.
4. **Ultra-Scale Operational Big Data (75 runs):** 10M, 50M, and 100M rows (32.56 GB BIGFILE) + 25M external JSON events.

## Quick CLI Usage

```bash
python 05_advisor_cli/plsql_finops_advisor.py --rows-m 100 --sec 147.53 --cores 4 --egress-gb 0.0
```
