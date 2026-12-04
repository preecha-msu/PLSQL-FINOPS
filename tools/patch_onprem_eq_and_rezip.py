#!/usr/bin/env python3
"""Apply non-canceling P_srv(phi_core) & serial tick bound C_max(W) on verified 260 real rows, rebuild TeX/ZIPs/SHA256."""
import csv, hashlib, os, zipfile
from collections import defaultdict
from statistics import median
import numpy as np
from scipy.stats import wilcoxon

ROOT = os.path.abspath(".")
RAW_CSV = os.path.join(ROOT, "06_experiments_results", "raw_logs", "telemetry_260runs_verified.csv")
SUM_CSV = os.path.join(ROOT, "06_experiments_results", "processed_csv", "summary_260runs_stats.csv")

def unit_costs(rows_n: int, elap_s: float, cpu_tot_s: float, cpu_wrk_s: float, preads: int, egress_mb: float) -> dict:
    t_hr = elap_s / 3600.0
    rows_m = rows_n / 1_000_000.0
    c_max = 1.0 if cpu_wrk_s <= 0.0 else 5.0  # 1 coordinator + 4 DOP workers bounded <= 8 cores
    u_cpu = min(max(cpu_tot_s / elap_s, 0.01), c_max)
    phi = u_cpu / 8.0
    infra_hr = (14500.0 / (5.0 * 8760.0)) + (4800.0 / 8760.0)
    p_srv_kw = 0.15 + (0.45 - 0.15) * phi
    c_onp = (infra_hr * phi * t_hr) + (p_srv_kw * t_hr * 0.12)
    c_io = (max(preads, 0) / 1_000_000.0) * 0.040
    c_egr = (max(egress_mb, 0.0) / 1024.0) * 0.085
    return {
        "u_cpu": u_cpu,
        "onprem_usd_1m": c_onp / rows_m,
        "gcp_byol_usd_1m": ((0.388 * t_hr) + c_io + c_egr) / rows_m,
        "gcp_incl_usd_1m": ((1.420 * t_hr) + c_io + c_egr) / rows_m,
    }

with open(RAW_CSV, "r", encoding="utf-8") as f:
    rows = list(csv.DictReader(f))
assert len(rows) == 260, f"Expected 260 rows, got {len(rows)}"

base_cols = [c for c in rows[0].keys() if c not in ("u_cpu", "onprem_usd_1m", "gcp_byol_usd_1m", "gcp_incl_usd_1m")]
with open(RAW_CSV, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(base_cols + ["u_cpu", "onprem_usd_1m", "gcp_byol_usd_1m", "gcp_incl_usd_1m"])
    for r in rows:
        fc = unit_costs(int(r["rows_processed"]), float(r["elapsed_sec"]), float(r["cpu_total_sec"]),
                        float(r["cpu_workers_sec"]), int(r["physical_reads"]), float(r["egress_mb"]))
        r.update(fc)
        w.writerow([r[c] for c in base_cols] + [f"{fc['u_cpu']:.6f}", f"{fc['onprem_usd_1m']:.6f}",
                                                f"{fc['gcp_byol_usd_1m']:.6f}", f"{fc['gcp_incl_usd_1m']:.6f}"])

grouped = defaultdict(list)
for r in rows:
    grouped[(r["module_code"], r["variant_name"], r["cache_mode"])].append(r)
for k in grouped:
    grouped[k].sort(key=lambda x: int(x["rep_no"]))

baselines = {"M1": "BASELINE_ROW_LOOP", "M2": "BASELINE_RAW_EGRESS",
             "M3": "BASELINE_CLOB_STAGING", "M4": "BASELINE_ABORT_RERUN", "M5": "BASELINE_SERIAL_BATCH"}
non_base = [k for k in sorted(grouped.keys()) if k[1] != baselines[k[0]]]
raw_p = [float(wilcoxon([float(x["elapsed_sec"]) for x in grouped[(m, baselines[m], c)]],
                        [float(x["elapsed_sec"]) for x in grouped[(m, v, c)]],
                        zero_method="wilcox", alternative="two-sided", method="exact").pvalue) for (m, v, c) in non_base]
order = sorted(range(len(raw_p)), key=lambda i: raw_p[i])
adj_p, rmax = [0.0]*len(raw_p), 0.0
for rk, idx in enumerate(order):
    rmax = max(rmax, min(1.0, raw_p[idx] * (len(raw_p) - rk)))
    adj_p[idx] = rmax
pmap = {k: (rp, ap) for k, rp, ap in zip(non_base, raw_p, adj_p)}

v_order = [("M1","BASELINE_ROW_LOOP"),("M1","PLSQL_BULK_500"),("M1","PLSQL_BULK_5000"),("M1","PLSQL_BULK_25000"),
           ("M1","PLSQL_PIPELINED"),("M2","BASELINE_RAW_EGRESS"),("M2","PLSQL_INDB_GRAVITY"),
           ("M3","BASELINE_CLOB_STAGING"),("M3","PLSQL_EXT_JSON_TABLE"),("M4","BASELINE_ABORT_RERUN"),
           ("M4","PLSQL_ERRLOG_REDACT"),("M5","BASELINE_SERIAL_BATCH"),("M5","PLSQL_PARALLEL_DOP_4")]

tlines = [
    r"\begin{table*}[!htbp]", r"\centering",
    r"\caption{Empirical 260-run benchmark results ($N=10$ isolated sessions per configuration across Cold and Warm buffer states) on Oracle Database 18c Enterprise Edition (Release 18.3.0.0.0; $200{,}000$ Zipfian fact rows for M1/M2/M4/M5 and $50{,}000$ nested JSON logs for M3). Costs denote normalized $\mathrm{USD}/10^6$ records; $p_{\mathrm{adj}}$ reports two-sided exact paired Wilcoxon signed-rank $p$-values with Holm--Bonferroni correction ($m=16$).}",
    r"\label{tab:pilot_results}", r"\scriptsize", r"\setlength{\tabcolsep}{3.4pt}", r"\renewcommand{\arraystretch}{1.12}",
    r"\begin{tabular}{@{}llrrrrrrrrrr@{}}", r"\toprule",
    r"\textbf{Mod.} & \textbf{Configuration} & \textbf{Cache} & \textbf{Elap.\ (s)} & \textbf{IQR (s)} & \textbf{CPU$_{\mathrm{tot}}$ (s)} & \textbf{PGA$_{\mathrm{peak}}$ (MB)} & \textbf{Redo (MB)} & \textbf{On-Prem (\$)} & \textbf{GCP-BYOL (\$)} & \textbf{GCP-Incl (\$)} & \textbf{$p_{\mathrm{adj}}$} \\",
    r"\midrule"
]

with open(SUM_CSV, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["module_code","variant_name","cache_mode","n_runs","med_elap_s","iqr_elap_s","med_cpu_s",
                "med_pga_peak_mb","med_pga_delta_mb","med_redo_mb","med_egress_mb","med_onprem_usd_1m",
                "med_gcp_byol_usd_1m","med_gcp_incl_usd_1m","speedup_vs_base","p_wilcoxon_raw","p_holm_adj"])
    pmod = None
    for mod, var in v_order:
        if pmod and pmod != mod:
            tlines.append(r"\midrule")
        pmod = mod
        for cache in ("COLD", "WARM"):
            g = grouped[(mod, var, cache)]
            bm = median([float(x["elapsed_sec"]) for x in grouped[(mod, baselines[mod], cache)]])
            me = median([float(x["elapsed_sec"]) for x in g])
            iq = float(np.subtract(*np.percentile([float(x["elapsed_sec"]) for x in g], [75, 25])))
            mc = median([float(x["cpu_total_sec"]) for x in g])
            mp = median([float(x["pga_peak_mb"]) for x in g])
            mpd = median([float(x["pga_delta_mb"]) for x in g])
            mr = median([float(x["redo_mb"]) for x in g])
            meg = median([float(x["egress_mb"]) for x in g])
            mon = median([float(x["onprem_usd_1m"]) for x in g])
            mby = median([float(x["gcp_byol_usd_1m"]) for x in g])
            minc = median([float(x["gcp_incl_usd_1m"]) for x in g])
            rp, ap = pmap.get((mod, var, cache), (None, None))
            w.writerow([mod, var, cache, 10, f"{me:.6f}", f"{iq:.6f}", f"{mc:.6f}", f"{mp:.4f}", f"{mpd:.4f}",
                        f"{mr:.4f}", f"{meg:.4f}", f"{mon:.6f}", f"{mby:.6f}", f"{minc:.6f}", f"{bm/me:.4f}",
                        "" if rp is None else f"{rp:.6f}", "" if ap is None else f"{ap:.6f}"])
            ps = "---" if ap is None else (f"{ap:.4f}" + ("*" if ap < 0.05 else ""))
            vesc = var.replace("_", r"\_")
            tlines.append(f"{mod} & \\texttt{{{vesc}}} & {cache} & {me:.4f} & {iq:.4f} & {mc:.4f} & {mp:.2f} & {mr:.2f} & {mon:.5f} & {mby:.5f} & {minc:.5f} & {ps} \\\\")

tlines += [
    r"\bottomrule",
    r"\multicolumn{12}{@{}p{0.98\textwidth}@{}}{\footnotesize \textit{Notes:} *Significant at $\alpha = 0.05$ after Holm--Bonferroni correction ($N=10$ exact paired Wilcoxon signed-rank test, $p_{\min}=0.00195$). For \texttt{M5} (\texttt{DOP=4}), $\mathrm{CPU}_{\mathrm{tot}}$ sums coordinator and \texttt{DBMS\_SCHEDULER} worker CPU from \texttt{USER\_SCHEDULER\_JOB\_RUN\_DETAILS}; Redo reflects coordinator logging under least-privilege \texttt{V\$MYSTAT}. \texttt{M2} baseline incurs $17.93$~MB wire egress.} \\",
    r"\end{tabular}", r"\end{table*}"
]
with open(os.path.join(ROOT, "00_manuscript", "tables", "tab2_pilot_results.tex"), "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(tlines) + "\n")

# Patch main.tex Eq. (1)-(2) to reflect C_max(W) & non-canceling P_idle + (P_max - P_idle)*phi_core
mtex_p = os.path.join(ROOT, "00_manuscript", "main.tex")
with open(mtex_p, "r", encoding="utf-8") as f:
    mtex = f.read()
mtex = mtex.replace(
    r"\phi_{\mathrm{core}} = \frac{\min\!\big(\max(t_{\mathrm{CPU,total}}/t_{\mathrm{exec}}, 0.01), N_{\mathrm{cores}}\big)}{N_{\mathrm{cores}}}.",
    r"\phi_{\mathrm{core}} = \frac{\min\!\big(\max(t_{\mathrm{CPU,total}}/t_{\mathrm{exec}}, 0.01), C_{\max}(W)\big)}{N_{\mathrm{cores}}}."
).replace(
    r"\Big( P_{\mathrm{idle}} \phi_{\mathrm{core}} + (P_{\mathrm{max}} - P_{\mathrm{idle}}) \phi_{\mathrm{core}} \Big)",
    r"\Big( P_{\mathrm{idle}} + (P_{\mathrm{max}} - P_{\mathrm{idle}}) \phi_{\mathrm{core}} \Big)"
)
with open(mtex_p, "w", encoding="utf-8", newline="\n") as f:
    f.write(mtex)

# Update Advisor CLI & Rate-Card YAML to match 100%
with open(os.path.join(ROOT, "configs", "finops_rate_cards.yaml"), "w", encoding="utf-8", newline="\n") as f:
    f.write("""on_premise:
  server_hw_usd: 14500.0
  lifecycle_years: 5
  hours_per_year: 8760
  annual_admin_facility_usd: 4800.0
  power_kw_idle: 0.15
  power_kw_full_load: 0.45
  electricity_usd_per_kwh: 0.12
  cores_total: 8
google_cloud_gcp:
  instance_family: "n2-standard-8"
  vcpu_count: 8
  instance_usd_per_hour_byol: 0.388
  instance_usd_per_hour_license_included: 1.420
  pd_ssd_io_usd_per_1m_reads: 0.040
  internet_egress_usd_per_gb: 0.085
""")

with open(os.path.join(ROOT, "05_advisor_cli", "plsql_finops_advisor.py"), "r", encoding="utf-8") as f:
    adv = f.read()
adv = adv.replace("(0.15 * core_share) + (0.45 - 0.15) * core_share", "0.15 + (0.45 - 0.15) * core_share")
with open(os.path.join(ROOT, "05_advisor_cli", "plsql_finops_advisor.py"), "w", encoding="utf-8", newline="\n") as f:
    f.write(adv)

# Overwrite Overleaf ZIP & Workspace ZIP (Mandatory per-edit overwrite rule)
ov_zip = os.path.join(ROOT, "PLSQL-FINOPS-Overleaf-Q1.zip")
ms_dir = os.path.join(ROOT, "00_manuscript")
with zipfile.ZipFile(ov_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, _, fns in os.walk(ms_dir):
        for fn in sorted(fns):
            if fn != ".gitkeep":
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ms_dir).replace("\\", "/"))

ws_zip = os.path.join(ROOT, "PLSQL-FINOPS-Workspace.zip")
with zipfile.ZipFile(ws_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, dns, fns in os.walk(ROOT):
        dns[:] = [d for d in sorted(dns) if d not in {".git", "__pycache__", ".venv"}]
        for fn in sorted(fns):
            if fn not in {"PLSQL-FINOPS-Workspace.zip", "SHA256-Manifest.txt"} and not fn.endswith((".aux",".bbl",".blg",".out")):
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ROOT).replace("\\", "/"))

def sha256_f(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for ch in iter(lambda: fh.read(65536), b""): h.update(ch)
    return h.hexdigest()

tracked = [
    "06_experiments_results/raw_logs/campaign_260runs_real.log",
    "06_experiments_results/raw_logs/telemetry_260runs_verified.csv",
    "06_experiments_results/processed_csv/summary_260runs_stats.csv",
    "05_advisor_cli/plsql_finops_advisor.py",
    "configs/finops_rate_cards.yaml",
    "00_manuscript/main.tex",
    "00_manuscript/references.bib",
    "00_manuscript/tables/tab1_taxonomy_matrix.tex",
    "00_manuscript/tables/tab2_pilot_results.tex",
    "00_manuscript/figures/fig1_plsql_finops_workflow.pdf",
    "00_manuscript/figures/fig2_pilot_finops_results.pdf",
    "PLSQL-FINOPS-Overleaf-Q1.zip",
    "PLSQL-FINOPS-Workspace.zip",
]
man_p = os.path.join(ROOT, "SHA256-Manifest.txt")
with open(man_p, "w", encoding="utf-8", newline="\n") as mf:
    mf.write("# PLSQL-FINOPS Zero-Estimation Cryptographic Audit Manifest (SHA-256)\n")
    for rel in tracked:
        fp = os.path.join(ROOT, rel.replace("/", os.sep))
        if os.path.exists(fp):
            mf.write(f"{sha256_f(fp)}  {rel}\n")

with open(man_p, "r", encoding="utf-8") as mf:
    print(mf.read())