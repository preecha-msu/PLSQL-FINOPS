#!/usr/bin/env python3
import csv, os, time
import oracledb

BAR = chr(124)
ROOT = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS"
LOG_FILE = os.path.join(ROOT, "06_experiments_results/raw_logs/campaign_10m_smoke.log")
CSV_FILE = os.path.join(ROOT, "06_experiments_results/raw_logs/telemetry_10m_smoke.csv")
os.makedirs(os.path.dirname(LOG_FILE), exist_ok=True)

def log_print(msg: str):
    print(msg, flush=True)
    with open(LOG_FILE, "a", encoding="utf-8", newline="\n") as fh:
        fh.write(msg + "\n")

FINOPS_PWD = None
for cand in ["FinOps2026#Bench", "FinOps2026_Bench"]:
    try:
        c = oracledb.connect(user="finops_bench", password=cand, dsn="localhost:1521/itmsu")
        c.close()
        FINOPS_PWD = cand
        break
    except Exception:
        pass
if not FINOPS_PWD:
    raise RuntimeError("Could not authenticate finops_bench on localhost:1521/itmsu")

conn = oracledb.connect(user="finops_bench", password=FINOPS_PWD, dsn="localhost:1521/itmsu")
cur = conn.cursor()

# 1. Dynamically build UPDATE for FINOPS_ACTIVE_CONTEXT using only existing columns
cur.execute("""
    SELECT column_name FROM user_tab_columns
     WHERE table_name = 'FINOPS_ACTIVE_CONTEXT'
     ORDER BY column_id
""")
ctx_cols = {r[0] for r in cur.fetchall()}
log_print(f"=== [1/3] VERIFYING 10M DATASET & CONTEXT COLUMNS ({sorted(ctx_cols)}) ===")

cur.execute("SELECT COUNT(*) FROM finops_fact_src")
fact_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM finops_dirty_src")
dirty_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM finops_ledger_m5")
ledger_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM finops_ext_json_lake")
json_cnt = cur.fetchone()[0]
log_print(f"    fact_src={fact_cnt:,d} :: dirty_src={dirty_cnt:,d} :: ledger_m5={ledger_cnt:,d} :: json_lake={json_cnt:,d}")

if fact_cnt == 10_000_000 and dirty_cnt == 10_000_000 and ledger_cnt > 0 and json_cnt == 2_500_000:
    sets = []
    if "CAMPAIGN_TAG" in ctx_cols: sets.append("campaign_tag = 'BIGDATA_10M_SMOKE'")
    if "SCALE_FACTOR" in ctx_cols: sets.append("scale_factor = 10000")
    if "SKEW_MODE"    in ctx_cols: sets.append("skew_mode    = 'ZIPFIAN'")
    if "DIRTY_RATE"   in ctx_cols: sets.append("dirty_rate   = 0.05")
    if "FLUSH_SHARED" in ctx_cols: sets.append("flush_shared = 'N'")
    if "LOG_TARGET"   in ctx_cols: sets.append("log_target   = 'V3'")
    cur.execute("UPDATE finops_active_context SET " + ", ".join(sets))
    conn.commit()
    log_print("    ==> All 10M relational & 2.5M JSON datasets verified intact! Skipping re-seed.")
else:
    log_print("    ==> Incomplete auxiliary tables detected; running sp_seed_scale_data(10000)...")
    t0 = time.perf_counter()
    cur.callproc("sp_seed_scale_data", [10000, 1000, "ZIPFIAN", 0.05, "BIGDATA_10M_SMOKE", "N", "Y"])
    log_print(f"    ==> Seeded in {time.perf_counter() - t0:.2f} s")

log_print("\n=== [2/3] RUNNING & CHECKPOINTING 10,000,000-ROW WORKLOADS (CRASH-SAFE) ===")
workloads_10m = [
    ("M1", "PLSQL_BULK_5000",       "BEGIN pkg_m1_elt.run_m1_plsql_bulk_forall(5000, 'COLD', 1); END;"),
    ("M1", "PLSQL_PIPELINED",       "BEGIN pkg_m1_elt.run_m1_plsql_pipelined('COLD', 1); END;"),
    ("M2", "BASELINE_RAW_EGRESS",   "BEGIN pkg_m2_gravity.run_m2_baseline_sim_egress('COLD', 1); END;"),
    ("M2", "PLSQL_INDB_GRAVITY",    "BEGIN pkg_m2_gravity.run_m2_plsql_indb_gravity('COLD', 1); END;"),
    ("M3", "PLSQL_EXT_JSON_TABLE",  "BEGIN pkg_m3_json.run_m3_plsql_ext_jsontable('COLD', 1); END;"),
    ("M4", "PLSQL_ERRLOG_REDACT",   "BEGIN pkg_m4_gov.run_m4_plsql_errlog_redact('COLD', 1); END;"),
    ("M5", "BASELINE_SERIAL_BATCH", "BEGIN pkg_m5_parallel.run_m5_baseline_serial('COLD', 1); END;"),
    ("M5", "PLSQL_PARALLEL_DOP_4",  "BEGIN pkg_m5_parallel.run_m5_plsql_parallel_chunks(4, 'COLD', 1); END;"),
]

for mod, vname, w_sql in workloads_10m:
    cur.execute("""
        SELECT COUNT(*) FROM plsql_finops_multiscale_v3
         WHERE campaign_tag = 'BIGDATA_10M_SMOKE' AND module_code = :m AND variant_name = :v
    """, m=mod, v=vname)
    if cur.fetchone()[0] > 0:
        log_print(f"    [SKIP - ALREADY SAVED] {mod} {vname}")
        continue

    w_conn = oracledb.connect(user="finops_bench", password=FINOPS_PWD, dsn="localhost:1521/itmsu")
    w_cur = w_conn.cursor()
    tw = time.perf_counter()
    w_cur.execute(w_sql)
    w_conn.commit()
    w_conn.close()
    log_print(f"    [SAVED] {mod} {vname:<24s} finished in {time.perf_counter() - tw:7.2f} s")

log_print("\n=== [3/3] EXPORTING PERMANENT CSV & SUMMARY AT 10,000,000 ROWS (10^7) ===")
cur.execute("""
    SELECT run_id, campaign_tag, scale_factor, skew_mode, dirty_rate,
           module_code, variant_name, cache_mode, rep_no,
           rows_processed, elapsed_sec, cpu_coord_sec, cpu_workers_sec, cpu_total_sec,
           pga_start_mb, pga_peak_mb, pga_delta_mb,
           logical_gets, physical_reads, redo_mb, egress_mb,
           TO_CHAR(captured_utc, 'YYYY-MM-DD"T"HH24:MI:SS.FF6"Z"') AS captured_utc
      FROM plsql_finops_multiscale_v3
     WHERE campaign_tag = 'BIGDATA_10M_SMOKE'
     ORDER BY run_id
""")
cols = [d[0].lower() for d in cur.description]
rows = cur.fetchall()

with open(CSV_FILE, "w", encoding="utf-8", newline="\n") as cf:
    writer = csv.writer(cf, lineterminator="\n")
    writer.writerow(cols)
    writer.writerows(rows)

cur.execute("SELECT ROUND(NVL(SUM(bytes),0)/1024/1024/1024, 2) FROM user_segments WHERE tablespace_name = 'FINOPS_BIG_TBS'")
final_gb = cur.fetchone()[0]

hdr = f"MOD {BAR} VARIANT                  {BAR} ROWS_PROCESSED {BAR} ELAPSED_S {BAR} CPU_TOT_S {BAR} PGA_MB {BAR} REDO_MB  {BAR} EGRESS_MB"
log_print("\n" + hdr)
log_print("-" * 104)
for r in rows:
    log_print(f"{r[5]:<3s} {BAR} {r[6]:<24s} {BAR} {r[9]:14,d} {BAR} {r[10]:9.4f} {BAR} {r[13]:9.4f} {BAR} {r[15]:6.2f} {BAR} {r[19]:8.2f} {BAR} {r[20]:9.2f}")

log_print(f"\n==> Permanent CSV saved to : {CSV_FILE}")
log_print(f"==> Permanent Log saved to : {LOG_FILE}")
log_print(f"==> Total Segment Footprint on E:\\ FINOPS_BIG_TBS = {final_gb:.2f} GB")
conn.close()
