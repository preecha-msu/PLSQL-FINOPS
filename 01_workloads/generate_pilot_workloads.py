#!/usr/bin/env python3
"""
PLSQL-FINOPS Phase 1: Deterministic Synthetic Big Data Workload Generator
"""
import argparse
import bisect
import csv
import hashlib
import json
import os
import random
from datetime import datetime, timedelta


def build_zipf_cdf(n_items: int, alpha: float = 1.2):
    weights = [1.0 / ((i + 1) ** alpha) for i in range(n_items)]
    total = sum(weights)
    cdf, running = [], 0.0
    for w in weights:
        running += w / total
        cdf.append(running)
    return cdf


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def generate_all(out_dir: str, rows: int, accounts: int, dirty_rate: float, seed: int):
    os.makedirs(out_dir, exist_ok=True)
    rng = random.Random(seed)
    regions = ["TH-BKK", "TH-KKN", "SG-SIN", "US-CENTRAL1", "ASIA-SE1"]
    tiers = ["STANDARD", "GOLD", "PLATINUM", "INSTITUTIONAL"]
    channels = ["MOBILE", "API_GW", "BRANCH", "POS_QR"]
    tx_types = ["TRANSFER", "PAYMENT", "SETTLEMENT", "FX_SWAP"]

    master_path = os.path.join(out_dir, "master_accounts.csv")
    with open(master_path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["acct_id", "region_code", "risk_tier", "credit_limit", "active_flag"])
        for aid in range(1, accounts + 1):
            w.writerow([aid, regions[aid % len(regions)], tiers[aid % len(tiers)], f"{rng.uniform(20000.0, 1000000.0):.2f}", "Y"])

    cdf = build_zipf_cdf(accounts, alpha=1.2)
    base_ts = datetime(2026, 12, 1, 0, 0, 0)

    def sample_zipf():
        return min(bisect.bisect_left(cdf, rng.random()) + 1, accounts)

    for skew_mode in ("uniform", "zipfian"):
        fact_path = os.path.join(out_dir, f"fact_tx_{skew_mode}.csv")
        with open(fact_path, "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["tx_id", "acct_id", "tx_type", "amount", "fee_rate", "channel", "anomaly_score", "tx_ts"])
            for tid in range(1, rows + 1):
                aid = rng.randint(1, accounts) if skew_mode == "uniform" else sample_zipf()
                amt = rng.uniform(25.0, 50000.0)
                anom = rng.uniform(0.9200, 0.9999) if (tid % 100 == 0) else rng.uniform(0.0010, 0.8500)
                ts_str = (base_ts + timedelta(seconds=tid % 86400)).strftime("%Y-%m-%d %H:%M:%S")
                w.writerow([tid, aid, tx_types[tid % len(tx_types)], f"{amt:.2f}", "0.0125", channels[tid % len(channels)], f"{anom:.4f}", ts_str])

    json_rows = max(rows // 4, 20000)
    json_path = os.path.join(out_dir, "nested_events_lake.jsonl")
    with open(json_path, "w", encoding="utf-8") as f:
        for eid in range(1, json_rows + 1):
            aid = sample_zipf()
            doc = {
                "event_id": eid,
                "acct_id": aid,
                "event_ts": (base_ts + timedelta(seconds=eid % 86400)).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "device": {"os": "Android" if eid % 2 == 0 else "iOS", "ip_region": regions[aid % len(regions)]},
                "metrics": {"latency_ms": rng.randint(8, 920), "retry_cnt": eid % 4},
                "items": [
                    {"sku": f"SKU-{eid % 200:04d}", "qty": (eid % 5) + 1, "unit_price": round(rng.uniform(15.0, 1200.0), 2)},
                    {"sku": f"SKU-{(eid + 7) % 200:04d}", "qty": 1, "unit_price": round(rng.uniform(10.0, 400.0), 2)},
                ],
            }
            f.write(json.dumps(doc, separators=(",", ":")) + "\n")

    dirty_path = os.path.join(out_dir, "dirty_pii_stream.csv")
    dirty_cnt = 0
    with open(dirty_path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["rec_id", "acct_id", "amount", "national_id", "email", "card_pan"])
        for rid in range(1, rows + 1):
            is_dirty = (rid > int(rows * 0.85)) and (rng.random() < (dirty_rate / 0.15))
            aid = rng.randint(1, accounts)
            if is_dirty:
                dirty_cnt += 1
                amt = -rng.uniform(10.0, 999.0)
                nat_id = ""
            else:
                amt = rng.uniform(10.0, 5000.0)
                nat_id = f"14401{rid % 100000000:08d}"
            w.writerow([rid, aid, f"{amt:.2f}", nat_id, f"cust_{aid}@enterprise.co.th", f"4532-7700-1234-{aid % 10000:04d}"])

    manifest_path = os.path.join(out_dir, "pilot_workload_sha256.txt")
    with open(manifest_path, "w", encoding="utf-8") as mf:
        for fn in sorted(os.listdir(out_dir)):
            if fn == "pilot_workload_sha256.txt":
                continue
            fp = os.path.join(out_dir, fn)
            if os.path.isfile(fp):
                digest = sha256_file(fp)
                size_mb = os.path.getsize(fp) / (1024 * 1024)
                mf.write(f"{digest}  {fn}  ({size_mb:.2f} MB)\n")
                print(f"  [OK] {fn:<28s} | {size_mb:7.2f} MB | SHA-256: {digest[:16]}...")
    print(f"  [SUMMARY] Rows={rows:,} | JSON Docs={json_rows:,} | Dirty Injected={dirty_cnt:,}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default="01_workloads/pilot_generated")
    ap.add_argument("--rows", type=int, default=200000)
    ap.add_argument("--accounts", type=int, default=10000)
    ap.add_argument("--dirty-rate", type=float, default=0.05)
    ap.add_argument("--seed", type=int, default=42)
    args = ap.parse_args()
    generate_all(args.out_dir, args.rows, args.accounts, args.dirty_rate, args.seed)