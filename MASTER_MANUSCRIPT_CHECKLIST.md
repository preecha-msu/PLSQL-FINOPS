# Master Checklist: Definitive PLSQL-FINOPS Q1 Manuscript (IEEE Transactions on Cloud Computing)
- **Verified Rebuild Timestamp:** 2026-12-11 16:38:25
- **Main PDF:** `PLSQL-FINOPS-V2-IEEE-TCC-Manuscript.pdf` (11 pages, 6 Vector Figures, 7 Complete Tables, 16 Full References)
- **Overleaf Package:** `PLSQL-FINOPS-V2-Overleaf-IEEE-TCC.zip`

## All Previously Missing / Broken Items Resolved
- [x] **Full Q1 Transaction Depth Restored:** Expanded from ~600-word skeleton to full 8-section, 14-subsection academic manuscript (RQ1--RQ4, related work synthesis, 2D M1--M7 taxonomy, Eqs. 1--8 FinOps & licensing break-even derivations, detailed discussion of all 6 figures & 7 tables, 4 actionable adoption rules, validity threats).
- [x] **Exact 10M / 50M / 100M Oracle GCP Tier Alignment:** Fixed tier grouping on `telemetry_gcp_ultrascale_100m.csv` (e.g., 100M Oracle GCP `M1_OPT=171.77s`, `M2_OPT=12.08s`, `M3_OPT=141.06s`, `M4_OPT=569.59s`, `M5=94.23s -> 39.07s/36.09s`), matching V1 Table 7 100%.
- [x] **Restored Missing DuckDB Row in M7 Storage Table:** Table 5(b) now includes all 4 engines (`Oracle -41.0%`, `PostgreSQL 0.0%`, `MySQL -53.1%`, `DuckDB -81.8%` with write speedups and annual `pd-ssd` savings).
- [x] **Replaced Wrong `5_december.jpg` With Native Vector Unified-Style Figure 1:** Rendered 4-Phase + 7-Module (`M1`--`M7`) + 4-Engine + Right-Audit diagram directly as crisp vector PDF (`fig1_arch_4engine_finops_framework.pdf`).
- [x] **Fixed Overlapping Page-1 Author / ORCID / Mahasarakham University Footnote:** Combined affiliation, ORCID (`0000-0000-0000-0000`), Mahasarakham University funding statement, and GitHub URL cleanly inside `\IEEEcompsocitemizethanks`.
- [x] **Full 16-Reference Bibliography & Float Barrier:** Restored complete author/volume/page citations and flushed all floats strictly before `Acknowledgments` and `References`.
