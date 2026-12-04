#!/usr/bin/env python3
"""PLSQL-FINOPS Advisor CLI (Verified Equations 1 & 2, Zero Double-vCPU Scaling)."""
import argparse

def compute_costs(rows_m: float, exec_sec: float, cpu_sec: float, phys_reads: int = 0,
                  egress_gb: float = 0.0, discount: float = 0.0) -> dict:
    if rows_m <= 0 or exec_sec <= 0 or cpu_sec < 0 or not (0.0 <= discount < 100.0):
        raise ValueError("Invalid non-positive workload parameters or discount out of [0, 100).")
    t_hr = exec_sec / 3600.0
    disc = 1.0 - (discount / 100.0)
    u_cpu = min(max(cpu_sec / exec_sec, 0.01), 8.0)
    core_share = u_cpu / 8.0
    infra_hr = (14500.0 / (5.0 * 8760.0)) + (4800.0 / 8760.0)
    p_eff_kw = 0.15 + (0.45 - 0.15) * core_share
    c_onprem = (infra_hr * core_share * t_hr) + (p_eff_kw * t_hr * 0.12)
    c_io = (max(phys_reads, 0) / 1_000_000.0) * 0.040 * disc
    c_egress = max(egress_gb, 0.0) * 0.085 * disc
    c_gcp_byol = (0.388 * disc * t_hr) + c_io + c_egress
    c_gcp_incl = (1.420 * disc * t_hr) + c_io + c_egress
    return {
        "onprem_per_1m_usd": c_onprem / rows_m,
        "gcp_byol_per_1m_usd": c_gcp_byol / rows_m,
        "gcp_incl_per_1m_usd": c_gcp_incl / rows_m,
    }

if __name__ == "__main__":
    p = argparse.ArgumentParser(description="PLSQL-FINOPS 3-Regime Unit Cost Calculator")
    p.add_argument("--rows-m", type=float, default=0.2)
    p.add_argument("--sec", type=float, default=1.1925)
    p.add_argument("--cpu-sec", type=float, default=1.155)
    p.add_argument("--phys-reads", type=int, default=0)
    p.add_argument("--egress-gb", type=float, default=0.0)
    p.add_argument("--discount", type=float, default=0.0)
    a = p.parse_args()
    for k, v in compute_costs(a.rows_m, a.sec, a.cpu_sec, a.phys_reads, a.egress_gb, a.discount).items():
        print(f"{k:<22s}: ${v:.6f}")
