#!/usr/bin/env python3
import subprocess, sys
import oracledb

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

print("=== [1/3] WIDENING NUMERIC PRECISION TO NUMBER(38, scale) FOR 100M-ROW AGGREGATES ===")
target_tables = [
    "FINOPS_LEDGER_M5",
    "FINOPS_FACT_TARGET_M1",
    "FINOPS_M2_SUMMARY",
    "FINOPS_M3_SUMMARY",
    "FINOPS_FACT_CLEAN_M4",
    "PLSQL_FINOPS_MULTISCALE_V3",
]

for tbl in target_tables:
    cur.execute("""
        SELECT column_name, data_precision, data_scale
          FROM user_tab_columns
         WHERE table_name = :t
           AND data_type = 'NUMBER'
           AND data_precision IS NOT NULL
           AND data_precision < 38
           AND column_name NOT IN ('RUN_ID')
         ORDER BY column_id
    """, t=tbl)
    for col_name, prec, scale in cur.fetchall():
        sc = 0 if scale is None else int(scale)
        ddl = f'ALTER TABLE "{tbl}" MODIFY ("{col_name}" NUMBER(38, {sc}))'
        cur.execute(ddl)
        print(f"    Widened {tbl}.{col_name}: NUMBER({prec},{sc}) -> NUMBER(38,{sc})")

print("\n=== [2/3] RECOMPILING PACKAGES & VERIFYING 100M DATASET INTACT ===")
cur.execute("SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID' ORDER BY object_type")
for obj_n, obj_t in cur.fetchall():
    if obj_t == "PACKAGE BODY":
        cur.execute(f'ALTER PACKAGE "{obj_n}" COMPILE BODY')
    else:
        cur.execute(f'ALTER {obj_t} "{obj_n}" COMPILE')

cur.execute("SELECT COUNT(*) FROM user_objects WHERE status <> 'VALID'")
inv_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM finops_fact_src")
fact_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM plsql_finops_multiscale_v3 WHERE campaign_tag = 'ULTRASCALE_100M'")
done_cnt = cur.fetchone()[0]
print(f"    INVALID_COUNT = {inv_cnt}  ::  FINOPS_FACT_SRC = {fact_cnt:,d} rows  ::  Saved Runs = {done_cnt}/75")
conn.close()

if inv_cnt != 0:
    raise RuntimeError("Invalid objects remain in schema!")

print("\n=== [3/3] RESUMING 100M CAMPAIGN FROM EXACT CHECKPOINT (NO RE-SEED!) ===")
subprocess.run([sys.executable, "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS/tools/run_ultrascale_10m_50m_100m.py"], check=True)
