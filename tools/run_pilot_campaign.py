#!/usr/bin/env python3
"""
PLSQL-FINOPS Pilot Test Campaign Runner & 3-Regime FinOps Analyzer
"""
import argparse
import csv
import os
from collections import defaultdict

RATE_ONPREM_HW_USD = 14500.0
RATE_ONPREM_ADMIN_USD = 4800.0
RATE_ONPREM_LIFECYCLE_HR = 5 * 8760.0
RATE_ONPREM_CORES = 8.0
RATE_ONPREM_KW = 0.45
RATE_ONPREM_ELEC = 0.12

RATE_GCP_VCPU_HR_BYOL = 0.388
RATE_GCP_VCPU_HR_INCL = 1.420
RATE_GCP_EGRESS_GB = 0.085
RATE_GCP_IOPS_PER_1M = 0.05


def eval_3regime_finops(elapsed_sec: float, cpu_sec: float, phys_io: float, egress_bytes: float, discount_pct: float = 0.0):
    t_hr = max(elapsed_sec, 0.0001) / 3600.0
    disc = 1.0 - (discount_pct / 100.0)
    active_cores = min(max(cpu_sec / max(elapsed_sec, 0.0001), 0.25), RATE_ONPREM_CORES)
    egress_gb = max(egress_bytes, 0.0) / (1024.0 ** 3)
    io_millions = max(phys_io, 0.0) / 1_000_000.0

    fixed_pool_hr = (RATE_ONPREM_HW_USD / RATE_ONPREM_LIFECYCLE_HR) + (RATE_ONPREM_ADMIN_USD / 8760.0)
    c_onprem = (fixed_pool_hr * (active_cores / RATE_ONPREM_CORES) * t_hr) + (RATE_ONPREM_KW * t_hr * RATE_ONPREM_ELEC)
    c_gcp_byol = (RATE_GCP_VCPU_HR_BYOL * disc * t_hr) + (io_millions * RATE_GCP_IOPS_PER_1M * disc) + (egress_gb * RATE_GCP_EGRESS_GB * disc)
    c_gcp_incl = (RATE_GCP_VCPU_HR_INCL * disc * t_hr) + (io_millions * RATE_GCP_IOPS_PER_1M * disc) + (egress_gb * RATE_GCP_EGRESS_GB * disc)
    return {"c_onprem_usd": c_onprem, "c_gcp_byol_usd": c_gcp_byol, "c_gcp_incl_usd": c_gcp_incl}


def median_val(vals):
    s = sorted(vals)
    n = len(s)
    return 0.0 if n == 0 else (s[n // 2] if n % 2 == 1 else 0.5 * (s[n // 2 - 1] + s[n // 2]))


def summarize_csv_and_emit_latex(csv_path: str, out_tex_path: str, discount_pct: float = 0.0):
    groups = defaultdict(list)
    with open(csv_path, "r", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            groups[(row["module_code"], row["variant_name"], row["cache_mode"])].append(row)

    print("\n=== PLSQL-FINOPS Pilot Telemetry & 3-Regime FinOps Summary (Median) ===")
    hdr = f"{'Mod':<5} {'Variant':<24} {'Cache':<6} {'Elap(s)':>8} {'CPU(s)':>8} {'PGA(MB)':>8} {'Egress(MB)':>10} {'GCP_BYOL($/1M)':>15} {'GCP_Incl($/1M)':>15}"
    print(hdr + "\n" + "-" * len(hdr))

    tex_rows = []
    for (mod, var, cache), items in sorted(groups.items()):
        med_elap = median_val([float(x["elapsed_sec"]) for x in items])
        med_cpu = median_val([float(x["cpu_sec"]) for x in items])
        med_pga = median_val([float(x["pga_peak_mb"]) for x in items])
        med_io = median_val([float(x["physical_reads"]) for x in items])
        med_egress = median_val([float(x["egress_bytes_est"]) for x in items])
        rows_proc = max(median_val([float(x["rows_processed"]) for x in items]), 1.0)
        scale_1m = 1_000_000.0 / rows_proc

        costs = eval_3regime_finops(med_elap, med_cpu, med_io, med_egress, discount_pct)
        onprem_1m = costs["c_onprem_usd"] * scale_1m
        byol_1m = costs["c_gcp_byol_usd"] * scale_1m
        incl_1m = costs["c_gcp_incl_usd"] * scale_1m
        egress_mb = med_egress / (1024.0 * 1024.0)

        print(f"{mod:<5} {var:<24} {cache:<6} {med_elap:8.3f} {med_cpu:8.3f} {med_pga:8.2f} {egress_mb:10.2f} {byol_1m:15.5f} {incl_1m:15.5f}")
        var_tex = var.replace("_", r"\_")
        tex_rows.append(
            f"{mod} & \\texttt{{{var_tex}}} & {cache} & {med_elap:.3f} & {med_cpu:.3f} & {med_pga:.2f} & {egress_mb:.2f} & \\${onprem_1m:.4f} & \\${byol_1m:.4f} & \\${incl_1m:.4f} \\\\"
        )

    os.makedirs(os.path.dirname(out_tex_path), exist_ok=True)
    tex_table = (
        "\\begin{table*}[!t]\n\\centering\n"
        "\\caption{Pilot Empirical Telemetry and Normalized Unit Processing Costs ($\\mathrm{USD}/10^6$ Rows) Across Modules M1--M5}\n"
        "\\label{tab:pilot_results}\n\\footnotesize\n\\setlength{\\tabcolsep}{4.5pt}\n"
        "\\begin{tabular}{@{}lllrrrrrrr@{}}\n\\toprule\n"
        "\\textbf{Mod.} & \\textbf{Execution Variant} & \\textbf{Cache} & \\textbf{Elapsed (s)} & \\textbf{CPU (s)} & "
        "\\textbf{Peak PGA (MB)} & \\textbf{Egress (MB)} & \\textbf{On-Prem} & \\textbf{GCP BYOL} & \\textbf{GCP Incl.} \\\\\n\\midrule\n"
        + "\n".join(tex_rows)
        + "\n\\bottomrule\n\\end{tabular}\n\\end{table*}\n"
    )
    with open(out_tex_path, "w", encoding="utf-8") as tf:
        tf.write(tex_table)
    print(f"\n[OK] Exported IEEE TCC LaTeX Pilot Table -> {out_tex_path}")


def export_db_telemetry_to_csv(dsn: str, user: str, password: str, csv_out: str):
    import oracledb
    conn = oracledb.connect(user=user, password=password, dsn=dsn)
    cur = conn.cursor()
    cur.execute("""
        SELECT run_id, env_label, module_code, variant_name, skew_mode, cache_mode,
               repetition_no, rows_processed, elapsed_sec, cpu_sec, pga_delta_mb,
               pga_peak_mb, logical_gets, physical_reads, redo_size_mb, egress_bytes_est, notes
          FROM plsql_finops_telemetry_log
         ORDER BY run_id
    """)
    cols = [d[0].lower() for d in cur.description]
    os.makedirs(os.path.dirname(csv_out), exist_ok=True)
    with open(csv_out, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(cols)
        w.writerows(cur.fetchall())
    cur.close()
    conn.close()
    print(f"[OK] Pulled {csv_out} from Oracle V$MYSTAT log table.")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--pull-db", action="store_true", help="Pull telemetry CSV from live Oracle DB before FinOps calc")
    ap.add_argument("--dsn", default="localhost:1521/FREEPDB1")
    ap.add_argument("--user", default="finops_bench")
    ap.add_argument("--password", default="FinOps2026#Bench")
    ap.add_argument("--csv", default="06_experiments_results/raw_logs/pilot_telemetry_raw.csv")
    ap.add_argument("--out-tex", default="00_manuscript/tables/tab2_pilot_results.tex")
    ap.add_argument("--discount", type=float, default=0.0)
    args = ap.parse_args()

    if args.pull_db:
        export_db_telemetry_to_csv(args.dsn, args.user, args.password, args.csv)
    summarize_csv_and_emit_latex(args.csv, args.out_tex, args.discount)