#!/usr/bin/env python3
import time
import oracledb

BAR = chr(124)
CC  = BAR + BAR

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

# 1. Ensure all indexes are VALID after ALTER TABLE MOVE to FINOPS_BIG_TBS
cur.execute("SELECT index_name FROM user_indexes WHERE status = 'UNUSABLE'")
for (idx_name,) in cur.fetchall():
    cur.execute(f'ALTER INDEX "{idx_name}" REBUILD TABLESPACE finops_big_tbs')

# 2. Inspect exact columns of FINOPS_ACTIVE_CONTEXT
cur.execute("""
    SELECT column_name FROM user_tab_columns
     WHERE table_name = 'FINOPS_ACTIVE_CONTEXT'
     ORDER BY column_id
""")
ctx_cols = {r[0] for r in cur.fetchall()}

ctx_sets = []
if "CAMPAIGN_TAG" in ctx_cols: ctx_sets.append("campaign_tag = p_campaign_tag")
if "SCALE_FACTOR" in ctx_cols: ctx_sets.append("scale_factor = p_scale_factor")
if "SKEW_MODE"    in ctx_cols: ctx_sets.append("skew_mode    = UPPER(p_skew_mode)")
if "DIRTY_RATE"   in ctx_cols: ctx_sets.append("dirty_rate   = p_dirty_rate")
if "FLUSH_SHARED" in ctx_cols: ctx_sets.append("flush_shared = UPPER(p_flush_shared)")
if "LOG_TARGET"   in ctx_cols: ctx_sets.append("log_target   = 'V3'")
ctx_update_sql = "UPDATE finops_active_context SET " + ", ".join(ctx_sets) + ";"

# 3. Plain template string (immune to JSON curly-brace f-string collisions)
seeder_template = """
CREATE OR REPLACE PROCEDURE sp_seed_scale_data(
    p_scale_factor IN NUMBER   DEFAULT 200,
    p_base_unit    IN NUMBER   DEFAULT 1000,
    p_skew_mode    IN VARCHAR2 DEFAULT 'ZIPFIAN',
    p_dirty_rate   IN NUMBER   DEFAULT 0.05,
    p_campaign_tag IN VARCHAR2 DEFAULT 'MULTISCALE_7TIER',
    p_flush_shared IN VARCHAR2 DEFAULT 'N',
    p_seed_json    IN VARCHAR2 DEFAULT 'Y'
) IS
    v_rows       CONSTANT NUMBER := p_scale_factor * p_base_unit;
    v_accounts   CONSTANT NUMBER := GREATEST(1000, LEAST(250000, TRUNC(v_rows / 20)));
    v_json_cnt   CONSTANT NUMBER := GREATEST(250, TRUNC(v_rows / 4));
    v_dirty_mod  CONSTANT NUMBER := TRUNC(1 / GREATEST(p_dirty_rate, 0.01));
    v_eol        CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)__CC__CHR(10) ELSE CHR(10) END;
    v_file       UTL_FILE.FILE_TYPE;
    v_buf        VARCHAR2(32767) := '';
    v_line       VARCHAR2(400);
BEGIN
    __CTX_UPDATE__
    COMMIT;

    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_target_m1';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m2_summary';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m3_summary';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_clean_m4';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE err$_finops_fact_clean_m4';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_ledger_m5';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_json_clob_stg';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_dirty_src';
    BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_fact_src_acct'; EXCEPTION WHEN OTHERS THEN NULL; END;
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_src';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_master_accounts';

    -- 1. Master accounts (Cartesian safe up to 250,000 accounts)
    INSERT /*+ APPEND */ INTO finops_master_accounts (acct_id, region_code, risk_tier, credit_limit, active_flag)
    WITH g1k AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 1000)
    SELECT rid,
           DECODE(MOD(rid, 5), 0, 'TH-BKK', 1, 'TH-KKN', 2, 'SG-SIN', 3, 'US-CENTRAL1', 'ASIA-SE1'),
           DECODE(MOD(rid, 4), 0, 'INSTITUTIONAL', 1, 'PLATINUM', 2, 'GOLD', 'STANDARD'),
           ROUND(20000 + MOD(rid * 7919, 980000), 2),
           'Y'
      FROM (
          SELECT (a.n * 1000 + b.n + 1) AS rid
            FROM g1k a CROSS JOIN g1k b
           WHERE (a.n * 1000 + b.n + 1) <= v_accounts
      );
    COMMIT;

    -- 2. Fact source: 10,000 x 10,000 Cartesian generator -> supports 100,000,000 rows in <2 MB PGA
    INSERT /*+ APPEND */ INTO finops_fact_src (tx_id, acct_id, tx_type, amount, fee_rate, channel, anomaly_score, tx_ts)
    WITH g10k AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 10000)
    SELECT rid,
           CASE WHEN UPPER(p_skew_mode) = 'ZIPFIAN'
                THEN GREATEST(1, LEAST(v_accounts, TRUNC(POWER(ORA_HASH(rid, 999999) / 1000000, 2.8) * v_accounts) + 1))
                ELSE MOD(ORA_HASH(rid, 99999999), v_accounts) + 1
           END,
           DECODE(MOD(rid, 4), 0, 'TRANSFER', 1, 'PAYMENT', 2, 'SETTLEMENT', 'FX_SWAP'),
           ROUND(25 + MOD(ORA_HASH(rid, 4997500), 4997500) / 100, 2),
           0.0125,
           DECODE(MOD(rid, 4), 0, 'MOBILE', 1, 'API_GW', 2, 'BRANCH', 'POS_QR'),
           CASE WHEN MOD(rid, 100) = 0
                THEN ROUND(0.9200 + MOD(rid, 799) / 10000, 4)
                ELSE ROUND(0.0010 + MOD(rid * 17, 8490) / 10000, 4)
           END,
           TIMESTAMP '2026-12-01 00:00:00' + NUMTODSINTERVAL(MOD(rid, 86400), 'SECOND')
      FROM (
          SELECT (a.n * 10000 + b.n + 1) AS rid
            FROM g10k a CROSS JOIN g10k b
           WHERE (a.n * 10000 + b.n + 1) <= v_rows
      );
    COMMIT;

    EXECUTE IMMEDIATE 'CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id) NOLOGGING TABLESPACE finops_big_tbs';

    -- 3. Dirty + PII dataset (clean rows ordered first so M4 baseline experiences realistic late-batch rollback)
    INSERT /*+ APPEND */ INTO finops_dirty_src (rec_id, acct_id, amount, national_id, email, card_pan)
    SELECT tx_id,
           acct_id,
           CASE WHEN MOD(tx_id, v_dirty_mod) = 0 THEN -ABS(amount) ELSE amount END,
           '14401' __CC__ LPAD(MOD(tx_id, 100000000), 8, '0'),
           'cust_' __CC__ acct_id __CC__ '@enterprise.co.th',
           '4532-7700-1234-' __CC__ LPAD(MOD(acct_id, 10000), 4, '0')
      FROM finops_fact_src;
    COMMIT;

    -- 4. Ledger table for M5
    INSERT /*+ APPEND */ INTO finops_ledger_m5 (acct_id, region_code, tx_count, rolling_exposure, util_ratio, updated_tag)
    SELECT acct_id, region_code, 0, 0, 0, 'INIT'
      FROM finops_master_accounts;
    COMMIT;

    -- 5. Buffered 32KB JSONL writer matching PKG_M3_JSON paths
    IF UPPER(p_seed_json) = 'Y' THEN
        v_file := UTL_FILE.FOPEN('FINOPS_EXT_DIR', 'nested_events_lake.jsonl', 'wb', 32767);
        FOR r IN (
            WITH g10k AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 10000)
            SELECT '{"event_id":' __CC__ rid __CC__
                   ',"acct_id":' __CC__ (MOD(rid * 37, v_accounts) + 1) __CC__
                   ',"device":{"os":"' __CC__ CASE WHEN MOD(rid, 2) = 0 THEN 'Android' ELSE 'iOS' END __CC__ '"}' __CC__
                   ',"metrics":{"latency_ms":' __CC__ (15 + MOD(rid * 13, 600)) __CC__ '}' __CC__
                   ',"items":[{"sku":"SKU-' __CC__ LPAD(MOD(rid, 200), 4, '0') __CC__
                   '","qty":' __CC__ (MOD(rid, 4) + 1) __CC__ ',"unit_price":125.50}]}' AS jline
              FROM (
                  SELECT (a.n * 10000 + b.n + 1) AS rid
                    FROM g10k a CROSS JOIN g10k b
                   WHERE (a.n * 10000 + b.n + 1) <= v_json_cnt
              )
        ) LOOP
            v_line := r.jline __CC__ v_eol;
            IF LENGTHB(v_buf) + LENGTHB(v_line) > 32000 THEN
                UTL_FILE.PUT_RAW(v_file, UTL_RAW.CAST_TO_RAW(v_buf), TRUE);
                v_buf := v_line;
            ELSE
                v_buf := v_buf __CC__ v_line;
            END IF;
        END LOOP;
        IF LENGTHB(v_buf) > 0 THEN
            UTL_FILE.PUT_RAW(v_file, UTL_RAW.CAST_TO_RAW(v_buf), TRUE);
        END IF;
        UTL_FILE.FCLOSE(v_file);
    END IF;

    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_MASTER_ACCOUNTS');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_FACT_SRC');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_LEDGER_M5');
END sp_seed_scale_data;
"""

seeder_ddl = seeder_template.replace("__CTX_UPDATE__", ctx_update_sql).replace("__CC__", CC)
cur.execute(seeder_ddl)

# Recompile any invalidated views/packages after table move
cur.execute("SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID' ORDER BY object_type")
for obj_n, obj_t in cur.fetchall():
    if obj_t == "PACKAGE BODY":
        cur.execute(f'ALTER PACKAGE "{obj_n}" COMPILE BODY')
    else:
        cur.execute(f'ALTER {obj_t} "{obj_n}" COMPILE')

cur.execute("SELECT name, line, position, text FROM user_errors ORDER BY name, sequence")
errs = cur.fetchall()
if errs:
    for e in errs:
        print("COMPILE ERROR:", e)
    raise RuntimeError("Compilation errors detected!")

cur.execute("SELECT COUNT(*) FROM user_objects WHERE status <> 'VALID'")
print(f"==> [OK] Schema Revalidation Complete: INVALID_COUNT = {cur.fetchone()[0]}")

print("\n=== LIVE 10,000,000-ROW (10^7, S=10000 + 2.5M JSON DOCS) BENCHMARK ON E:\\ BIGFILE ===")
cur.execute("DELETE FROM plsql_finops_multiscale_v3 WHERE campaign_tag = 'SMOKE_10M'")
conn.commit()

t0 = time.perf_counter()
cur.callproc("sp_seed_scale_data", [10000, 1000, "ZIPFIAN", 0.05, "SMOKE_10M", "N", "Y"])
print(f"==> Seeded 10,000,000 Fact Rows + 10,000,000 Dirty Rows + 2,500,000 JSON Docs in {time.perf_counter() - t0:.2f} s!")

workloads_10m = [
    "BEGIN pkg_m1_elt.run_m1_plsql_bulk_forall(5000, 'COLD', 1); END;",
    "BEGIN pkg_m1_elt.run_m1_plsql_pipelined('COLD', 1); END;",
    "BEGIN pkg_m2_gravity.run_m2_baseline_sim_egress('COLD', 1); END;",
    "BEGIN pkg_m2_gravity.run_m2_plsql_indb_gravity('COLD', 1); END;",
    "BEGIN pkg_m3_json.run_m3_plsql_ext_jsontable('COLD', 1); END;",
    "BEGIN pkg_m4_gov.run_m4_plsql_errlog_redact('COLD', 1); END;",
    "BEGIN pkg_m5_parallel.run_m5_baseline_serial('COLD', 1); END;",
    "BEGIN pkg_m5_parallel.run_m5_plsql_parallel_chunks(4, 'COLD', 1); END;",
]
for w_sql in workloads_10m:
    tw = time.perf_counter()
    cur.execute(w_sql)
    print(f"    Finished {w_sql[6:46]:<40s} in {time.perf_counter() - tw:6.2f} s")

cur.execute("""
    SELECT module_code, variant_name, rows_processed, elapsed_sec, cpu_total_sec, pga_peak_mb, redo_mb, egress_mb
      FROM plsql_finops_multiscale_v3
     WHERE campaign_tag = 'SMOKE_10M'
     ORDER BY run_id
""")
print(f"\nMOD {BAR} VARIANT                  {BAR} ROWS_PROCESSED {BAR} ELAPSED_S {BAR} CPU_TOT_S {BAR} PGA_MB {BAR} REDO_MB  {BAR} EGRESS_MB")
print("-" * 102)
for r in cur.fetchall():
    print(f"{r[0]:<3s} {BAR} {r[1]:<24s} {BAR} {r[2]:14,d} {BAR} {r[3]:9.4f} {BAR} {r[4]:9.4f} {BAR} {r[5]:6.2f} {BAR} {r[6]:8.2f} {BAR} {r[7]:9.2f}")

cur.execute("SELECT ROUND(SUM(bytes)/1024/1024/1024, 2) FROM user_segments WHERE tablespace_name = 'FINOPS_BIG_TBS'")
seg_gb = cur.fetchone()[0]
print(f"\n==> Total Segment Size at 10,000,000 Rows on E:\\ FINOPS_BIG_TBS = {seg_gb:.2f} GB")

cur.execute("DELETE FROM plsql_finops_multiscale_v3 WHERE campaign_tag = 'SMOKE_10M'")
conn.commit()
conn.close()
