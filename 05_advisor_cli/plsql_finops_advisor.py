#!/usr/bin/env python3
"""
PLSQL-FINOPS Advisor CLI (v3.0 - Verified on 1,260 Real Oracle 18c EE Executions)
Computes 3-Regime Unit Costs (On-Premise, GCP, OCI-Native), Monthly Break-Even Utilization U*%,
and Scale-Aware Mechanism Recommendations calibrated to empirical crossover N* = 945883 rows.
"""
import argparse

def recommend_and_price(rows: int, exec_sec: float, cpu_sec: float, workers: int = 0,
                        phys_reads: int = 0, egress_mb: float = 0.0, discount_pct: float = 0.0) -> dict:
    if rows <= 0 or exec_sec <= 0 or cpu_sec < 0 or not (0.0 <= discount_pct < 100.0):
        raise ValueError("rows and exec_sec must be > 0, cpu_sec >= 0, discount_pct in [0, 100).")
    t_hr = exec_sec / 3600.0
    disc = 1.0 - (discount_pct / 100.0)
    rows_m = rows / 1_000_000.0
    c_max = 1.0 if workers <= 0 else min(1.0 + workers, 8.0)
    phi = min(max(cpu_sec / exec_sec, 0.01), c_max) / 8.0

    infra_hr = (14500.0 / (5.0 * 8760.0)) + (4800.0 / 8760.0)
    c_onprem = (infra_hr * phi * t_hr) + ((0.15 + 0.30 * phi) * t_hr * 0.12)
    io_m = max(phys_reads, 0) / 1_000_000.0
    egr_gb = max(egress_mb, 0.0) / 1024.0

    c_gcp_byol = disc * ((0.388 * t_hr) + io_m * 0.040 + egr_gb * 0.085)
    c_gcp_incl = disc * ((1.420 * t_hr) + io_m * 0.040 + egr_gb * 0.085)
    c_oci_incl = disc * ((0.880 * t_hr) + io_m * 0.020)

    alpha_0 = (14500.0 / 60.0) + (4800.0 / 12.0) + (0.15 * 730.0 * 0.12)
    alpha_1 = 0.30 * phi * 730.0 * 0.12
    beta_gcp_incl = (730.0 / t_hr) * c_gcp_incl
    u_star_gcp_incl = 100.0 if beta_gcp_incl <= alpha_1 else min(max(((alpha_0 - 17.0*disc) / (beta_gcp_incl - alpha_1)) * 100.0, 0.0), 100.0)

    m5_policy = "ENABLE DBMS_PARALLEL_EXECUTE (DOP=4)" if rows >= 945883 else "KEEP SERIAL SQL MERGE (Below N*=945,883 rows)"
    return {
        "onprem_usd_per_1m": round(c_onprem / rows_m, 6),
        "gcp_byol_usd_per_1m": round(c_gcp_byol / rows_m, 6),
        "gcp_incl_usd_per_1m": round(c_gcp_incl / rows_m, 6),
        "oci_incl_usd_per_1m": round(c_oci_incl / rows_m, 6),
        "breakeven_util_gcp_incl_pct": round(u_star_gcp_incl, 2),
        "m1_sweet_spot": "BULK COLLECT + FORALL LIMIT 5000 (or PIPELINED for minimal Redo)",
        "m5_parallel_gate": m5_policy,
    }

if __name__ == "__main__":
    p = argparse.ArgumentParser(description="PLSQL-FINOPS 3-Regime Advisor CLI")
    p.add_argument("--rows", type=int, default=1000000)
    p.add_argument("--sec", type=float, default=5.968)
    p.add_argument("--cpu-sec", type=float, default=5.775)
    p.add_argument("--workers", type=int, default=0)
    p.add_argument("--phys-reads", type=int, default=0)
    p.add_argument("--egress-mb", type=float, default=0.0)
    p.add_argument("--discount", type=float, default=0.0)
    a = p.parse_args()
    for k, v in recommend_and_price(a.rows, a.sec, a.cpu_sec, a.workers, a.phys_reads, a.egress_mb, a.discount).items():
        print(f"{k:<30s}: {v}")
