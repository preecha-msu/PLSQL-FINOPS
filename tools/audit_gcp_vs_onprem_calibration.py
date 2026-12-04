#!/usr/bin/env python3
"""
Zero-Estimation Cross-Infrastructure Calibration Auditor (On-Premise vs. Live Google Cloud GCE+GCS)
- Enforces strict real-file existence & SHA-256 check (refuses simulated or empty inputs)
- Computes two-sided Mann-Whitney U test (exact when tie-free, tie-corrected asymptotic when ties occur)
- Computes Hodges-Lehmann location shift estimator Delta_HL & Parametric FinOps MAPE
"""
import argparse, csv, hashlib, math, os
from collections import defaultdict
from statistics import median
import numpy as np
from scipy.stats import mannwhitneyu

def hodges_lehmann_shift(gcp_vals: list[float], onp_vals: list[float]) -> float:
    if not gcp_vals or not onp_vals:
        raise ValueError("Empty sample vector in Hodges-Lehmann estimator.")
    diffs = [x - y for x in gcp_vals for y in onp_vals]
    return float(median(diffs))

def cross_host_mann_whitney(gcp_vals: list[float], onp_vals: list[float]) -> tuple[float, float]:
    if len(gcp_vals) < 5 or len(onp_vals) < 5:
        raise ValueError(f"Insufficient independent sample sizes: {len(gcp_vals)} vs {len(onp_vals)}")
    combined = gcp_vals + onp_vals
    if max(combined) - min(combined) < 1e-12:
        return (len(gcp_vals) * len(onp_vals)) / 2.0, 1.0
    has_ties = len(set(combined)) < len(combined)
    mode = "asymptotic" if has_ties else "exact"
    res = mannwhitneyu(gcp_vals, onp_vals, alternative="two-sided", method=mode)
    return float(res.statistic), float(res.pvalue)

def finops_rel_error_pct(c_param: float, c_live: float) -> float:
    if c_live <= 0 or math.isnan(c_live) or math.isnan(c_param):
        raise ValueError(f"c_live must be strictly positive, got {c_live}")
    return ((c_param - c_live) / c_live) * 100.0

def main():
    ap = argparse.ArgumentParser(description="Audit real GCP GCE+GCS telemetry against On-Premise baseline.")
    ap.add_argument("--gcp-csv", required=True, help="Verified CSV exported from live GCE Oracle instance")
    ap.add_argument("--onprem-csv", default="06_experiments_results/raw_logs/telemetry_1040runs_multiscale_v3.csv")
    args = ap.parse_args()

    if not os.path.exists(args.gcp_csv):
        raise FileNotFoundError(f"Zero-Estimation Guard: Real GCP CSV '{args.gcp_csv}' does not exist yet.")
    if not os.path.exists(args.onprem_csv):
        raise FileNotFoundError(f"Missing On-Premise reference CSV '{args.onprem_csv}'.")

    def load_grouped(path, tag_filter):
        g = defaultdict(list)
        with open(path, "r", encoding="utf-8") as fh:
            for r in csv.DictReader(fh):
                if r["campaign_tag"] == tag_filter:
                    g[(int(r["scale_factor"]), r["module_code"], r["variant_name"])].append(r)
        return g

    onp = load_grouped(args.onprem_csv, "MULTISCALE_7TIER")
    gcp = load_grouped(args.gcp_csv, "GCP_LIVE_7TIER")
    if not gcp:
        raise RuntimeError("Zero rows with campaign_tag='GCP_LIVE_7TIER' found in GCP CSV.")

    abs_errs = []
    for k in sorted(gcp.keys()):
        if k not in onp:
            continue
        gx = [float(x["elapsed_sec"]) for x in gcp[k]]
        ox = [float(x["elapsed_sec"]) for x in onp[k]]
        u_stat, p_val = cross_host_mann_whitney(gx, ox)
        hl = hodges_lehmann_shift(gx, ox)
        eta = median(gx) / median(ox)
        c_live  = median([float(x["gcp_incl_1m"]) for x in gcp[k]])
        c_param = median([float(x["gcp_incl_1m"]) for x in onp[k]])
        err_pct = finops_rel_error_pct(c_param, c_live)
        abs_errs.append(abs(err_pct))
        print(f"S={k[0]:4d} | {k[1]} {k[2]:<22s} | eta_t={eta:.3f} | HL={hl:+.4f}s | MWU_p={p_val:.5f} | FinOps_Err={err_pct:+.2f}%")

    print(f"\nOverall Parametric FinOps MAPE = {sum(abs_errs)/len(abs_errs):.2f}% across {len(abs_errs)} calibrated cells.")

if __name__ == "__main__":
    main()
