import argparse

def compute_costs(rows_m, exec_sec, cores, egress_gb, discount=0.0):
    t_hr = exec_sec / 3600.0
    disc = 1.0 - (discount / 100.0)
    c_onprem = (((14500.0 / (5 * 8760)) + (4800.0 / 8760)) * (cores / 8.0) * t_hr) + (0.45 * t_hr * 0.12)
    c_gcp_byol = ((0.388 * disc) * t_hr) + (egress_gb * 0.085 * disc)
    c_gcp_incl = ((1.420 * disc) * t_hr) + (egress_gb * 0.085 * disc)
    return {"onprem_usd": c_onprem, "gcp_byol_usd": c_gcp_byol, "gcp_incl_usd": c_gcp_incl}

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--rows-m", type=float, default=10.0)
    p.add_argument("--sec", type=float, default=45.0)
    p.add_argument("--cores", type=float, default=4.0)
    p.add_argument("--egress-gb", type=float, default=0.5)
    p.add_argument("--discount", type=float, default=0.0)
    a = p.parse_args()
    for k, v in compute_costs(a.rows_m, a.sec, a.cores, a.egress_gb, a.discount).items():
        print("{:<18s}: ${:.5f}".format(k, v))