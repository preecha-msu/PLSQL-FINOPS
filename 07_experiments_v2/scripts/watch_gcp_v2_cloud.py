import datetime, json, subprocess, sys, time

BUCKET = "gs://cascade-sql-v4-msu-2026-finops-v2-lake/live/status.json"
TZ_TH  = datetime.timezone(datetime.timedelta(hours=7))

def now_th():
    return datetime.datetime.now(TZ_TH).strftime("%Y-%m-%d %H:%M:%S")

print(f"[{now_th()}] === GCP LIVE 3-ENGINE BENCHMARK MONITOR (Target: 636 Runs = 420 Core + 216 Ultra-Scale) ===", flush=True)
print(f"[{now_th()}] Waiting ~90-150s for VM boot + PostgreSQL 17 / MySQL 8.4 / DuckDB installation...", flush=True)

last_tot = -1
while True:
    res = subprocess.run(["gcloud.cmd", "storage", "cat", BUCKET], capture_output=True, text=True)
    if res.returncode == 0 and res.stdout.strip().startswith("{"):
        st = json.loads(res.stdout)
        tot = st["total_saved"]
        tgt = st["total_target"]
        pct = tot / tgt * 100.0
        el_m = max(0.1, float(st["elapsed_min"]))
        eta_str = f"ETA ~{((tgt - tot) * (el_m / tot)):.1f}m" if tot >= 10 else "ETA calibrating..."
        print(
            f"[{now_th()}] [{tot:>3}/{tgt} ({pct:5.1f}%)] Phase={st['phase']} | "
            f"Core={st['core_saved']}/420 | Ultra={st['ultra_saved']}/216 | "
            f"VM_DiskFree={st['disk_free_gb']}GB | {eta_str}\n"
            f"           -> {st['detail']}",
            flush=True
        )
        if st.get("error"):
            print(f"\n[{now_th()}] [CLOUD ERROR DETECTED]:\n{st['error']}", flush=True)
            break
        if st["phase"] == "COMPLETE_636_VERIFIED" or tot >= tgt:
            print(f"\n[{now_th()}] === [100% GCP 636 RUNS COMPLETE & UPLOADED TO GCS!] ===", flush=True)
            print("Ready to pull CSVs, verify SHA-256, and run terraform destroy!", flush=True)
            break
    else:
        print(f"[{now_th()}]   -> VM bootstrapping packages (PG17 + MySQL 8.4 + DuckDB + gcsfuse)...", flush=True)
    time.sleep(10)