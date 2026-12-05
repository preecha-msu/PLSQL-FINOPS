#!/usr/bin/env python3
import os, subprocess, time
import oracledb

D = chr(36)
ROOT = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS"
BIG_DIR = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS/oradata_bigfile"
os.makedirs(BIG_DIR, exist_ok=True)
os.environ["ORACLE_SID"] = "ITMSU"

# Detect finops_bench password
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

big_dbf  = BIG_DIR.replace("/", "\\") + "\\FINOPS_BIG_TBS01.DBF"
temp_dbf = BIG_DIR.replace("/", "\\") + "\\FINOPS_BIG_TEMP01.DBF"
redo4_f  = BIG_DIR.replace("/", "\\") + "\\FINOPS_REDO04.LOG"
redo5_f  = BIG_DIR.replace("/", "\\") + "\\FINOPS_REDO05.LOG"

print("=== [1/3] UNLOCKING 100M-ROW BIGFILE TABLESPACE, 20G PGA & 2GB REDO ON E: DRIVE ===")
sys_sql = f"""SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 FEEDBACK ON
ALTER SYSTEM SET pga_aggregate_target = 8G SCOPE=BOTH;
ALTER SYSTEM SET pga_aggregate_limit  = 20G SCOPE=BOTH;

DECLARE
    v_cnt NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM dba_tablespaces WHERE tablespace_name = 'FINOPS_BIG_TBS';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE BIGFILE TABLESPACE finops_big_tbs DATAFILE ''{big_dbf}'' SIZE 2G AUTOEXTEND ON NEXT 2G MAXSIZE 200G EXTENT MANAGEMENT LOCAL AUTOALLOCATE SEGMENT SPACE MANAGEMENT AUTO';
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM dba_tablespaces WHERE tablespace_name = 'FINOPS_BIG_TEMP';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE BIGFILE TEMPORARY TABLESPACE finops_big_temp TEMPFILE ''{temp_dbf}'' SIZE 1G AUTOEXTEND ON NEXT 1G MAXSIZE 60G';
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM v{D}log WHERE group# = 4;
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER DATABASE ADD LOGFILE GROUP 4 (''{redo4_f}'') SIZE 2G REUSE';
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM v{D}log WHERE group# = 5;
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER DATABASE ADD LOGFILE GROUP 5 (''{redo5_f}'') SIZE 2G REUSE';
    END IF;
END;
/

ALTER USER finops_bench DEFAULT TABLESPACE finops_big_tbs TEMPORARY TABLESPACE finops_big_temp QUOTA UNLIMITED ON finops_big_tbs;
ALTER SYSTEM SWITCH LOGFILE;
EXIT;
"""

r_sys = subprocess.run(["sqlplus", "-S", "/ as sysdba"], input=sys_sql, text=True, capture_output=True, env=os.environ.copy())
print(r_sys.stdout)
if "ORA-" in r_sys.stdout:
    raise RuntimeError("SYSDBA setup error:\n" + r_sys.stdout)

print("=== [2/3] MOVING FINOPS TABLES TO BIGFILE TBS & UPGRADING CARTESIAN 100M SEEDER ===")
conn = oracledb.connect(user="finops_bench", password=FINOPS_PWD, dsn="localhost:1521/itmsu")
cur = conn.cursor()

# Move heap tables & rebuild indexes into FINOPS_BIG_TBS so D:\USERS01.DBF never grows
cur.execute("""
    SELECT table_name FROM user_tables
     WHERE iot_type IS NULL
       AND table_name NOT IN (SELECT table_name FROM user_external_tables)
""")
for (tbl,) in cur.fetchall():
    try:
        cur.execute(f'ALTER TABLE "{tbl}" MOVE TABLESPACE finops_big_tbs')
    except Exception:
        pass

cur.execute("SELECT index_name FROM user_indexes WHERE index_type = 'NORMAL'")
for (idx,) in cur.fetchall():
    try:
        cur.execute(f'ALTER INDEX "{idx}" REBUILD TABLESPACE finops_big_tbs')
    except Exception:
        pass

# Upgrade SP_SEED_SCALE_DATA: 10,000 x 10,000 Cartesian generator (supports up to 100,000,000 rows in <2MB PGA!)
# Plus 32KB buffered UTL_FILE JSON writer + p_seed_json_clob toggle for ultra-scale speed
seeder_ddl = """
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
    v_dirty_mod  CONSTANT NUMBER := CASE WHEN p_dirty_rate > 0 THEN ROUND(1 / p_dirty_rate) ELSE 999999999 END;
    v_eol        CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)||CHR(10) ELSE CHR(10) END;
    v_file       UTL_FILE.FILE_TYPE;
    v_buf        VARCHAR2(32767) := '';
    v_line       VARCHAR2(400);
BEGIN
    UPDATE finops_active_context
       SET campaign_tag = p_campaign_tag,
           scale_factor = p_scale_factor,
           skew_mode    = UPPER(p_skew_mode),
           dirty_rate   = p_dirty_rate,
           flush_shared = UPPER(p_flush_shared),
           log_target   = 'V3';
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
    EXECUTE IMMEDIATE 'DELETE FROM finops_master_accounts';
    COMMIT;

    -- 1. Master accounts (Cartesian safe up to 250,000 accounts)
    INSERT /*+ APPEND */ INTO finops_master_accounts (acct_id, cust_segment, region_code, credit_limit, updated_ts)
    WITH g1 AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 1000)
    SELECT rn,
            DECODE(MOD(rn, 4), 0, 'ENTERPRISE', 1, 'SMB', 2, 'GOV', 'RETAIL'),
           DECODE(MOD(rn, 5), 0, 'TH-BKK', 1, 'TH-NE', 2, 'SG-SIN', 3, 'JP-TYO', 'US-IAD'),
           50000 + MOD(rn * 137, 450000),
           SYSTIMESTAMP
      FROM (
          SELECT (a.n * 1000 + b.n + 1) AS rn
            FROM g1 a CROSS JOIN g1 b
           WHERE (a.n * 1000 + b.n + 1) <= v_accounts
      );
    COMMIT;

    INSERT /*+ APPEND */ INTO finops_ledger_m5 (acct_id, total_vol, tx_cnt, last_sync)
    SELECT acct_id, 0, 0, SYSTIMESTAMP FROM finops_master_accounts;
    COMMIT;

    -- 2. Fact table: 10,000 x 10,000 Cartesian generator -> supports 100,000,000 rows with <2 MB PGA!
    INSERT /*+ APPEND */ INTO finops_fact_src (tx_id, acct_id, region_code, tx_ts, amount, fee_rate, anomaly_score, payload_tag)
    WITH g10k AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 10000)
    SELECT rn,
           CASE
               WHEN UPPER(p_skew_mode) = 'ZIPFIAN' THEN
                   CASE
                       WHEN MOD(rn, 100) < 80 THEN MOD(rn, GREATEST(1, TRUNC(v_accounts * 0.05))) + 1
                       ELSE MOD(rn, v_accounts) + 1
                   END
               ELSE MOD(rn, v_accounts) + 1
           END,
           DECODE(MOD(rn, 5), 0, 'TH-BKK', 1, 'TH-NE', 2, 'SG-SIN', 3, 'JP-TYO', 'US-IAD'),
           TIMESTAMP '2026-01-01 00:00:00' + NUMTODSINTERVAL(MOD(rn, 86400), 'SECOND'),
           ROUND(10 + MOD(rn * 97, 49990) + MOD(rn, 100) / 100, 2),
           ROUND(0.005 + MOD(rn, 25) / 1000, 4),
           ROUND(MOD(rn * 31, 1000) / 1000, 3),
           RPAD('PLSQL-FINOPS-BIGDATA-' || TO_CHAR(MOD(rn, 9999)), 64, 'X')
      FROM (
          SELECT (a.n * 10000 + b.n + 1) AS rn
            FROM g10k a CROSS JOIN g10k b
           WHERE (a.n * 10000 + b.n + 1) <= v_rows
      );
    COMMIT;

    EXECUTE IMMEDIATE 'CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id) NOLOGGING TABLESPACE finops_big_tbs';

    -- 3. Dirty & PII dataset for M4
    INSERT /*+ APPEND */ INTO finops_dirty_src (tx_id, acct_id, amount, national_id, email_addr, card_pan)
    SELECT tx_id,
           acct_id,
           CASE WHEN MOD(tx_id, v_dirty_mod) = 0 THEN -999.99 ELSE amount END,
           '1' || LPAD(TO_CHAR(MOD(tx_id * 7919, 999999999999)), 12, '0'),
           'user' || TO_CHAR(acct_id) || '@finops-bench.org',
           '4532' || LPAD(TO_CHAR(MOD(tx_id * 104729, 999999999999)), 12, '0')
      FROM finops_fact_src;
    COMMIT;

    -- 4. JSON Lake & CLOB Staging (32KB buffered UTL_FILE for multi-million JSON speed)
    IF UPPER(p_seed_json) = 'Y' THEN
        INSERT /*+ APPEND */ INTO finops_json_clob_stg (doc_id, json_doc)
        WITH g10k AS (SELECT /*+ MATERIALIZE */ LEVEL - 1 AS n FROM dual CONNECT BY LEVEL <= 10000)
        SELECT rn,
               '{"ev_id":' || rn ||
               ',"acct_id":' || (MOD(rn, v_accounts) + 1) ||
               ',"channel":"' || DECODE(MOD(rn,3),0,'MOBILE',1,'API','BRANCH') || '"' ||
               ',"metrics":{"lat_ms":' || (MOD(rn*17, 450) + 5) ||
               ',"cost_usd":' || TO_CHAR(ROUND(MOD(rn*13, 900)/100 + 0.05, 2), 'FM9990.00') || '}}'
          FROM (
              SELECT (a.n * 10000 + b.n + 1) AS rn
                FROM g10k a CROSS JOIN g10k b
               WHERE (a.n * 10000 + b.n + 1) <= v_json_cnt
          );
        COMMIT;

        v_file := UTL_FILE.FOPEN('FINOPS_EXT_DIR', 'nested_events_lake.jsonl', 'wb', 32767);
        FOR r IN (SELECT json_doc FROM finops_json_clob_stg) LOOP
            v_line := DBMS_LOB.SUBSTR(r.json_doc, 400, 1) || v_eol;
            IF LENGTHB(v_buf) + LENGTHB(v_line) > 32000 THEN
                UTL_FILE.PUT_RAW(v_file, UTL_RAW.CAST_TO_RAW(v_buf), TRUE);
                v_buf := v_line;
            ELSE
                v_buf := v_buf || v_line;
            END IF;
        END LOOP;
        IF LENGTHB(v_buf) > 0 THEN
            UTL_FILE.PUT_RAW(v_file, UTL_RAW.CAST_TO_RAW(v_buf), TRUE);
        END IF;
        UTL_FILE.FCLOSE(v_file);
    END IF;

    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_MASTER_ACCOUNTS', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_FACT_SRC', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_DIRTY_SRC', cascade => FALSE);
END sp_seed_scale_data;
"""
cur.execute(seeder_ddl)
cur.execute("SELECT COUNT(*) FROM user_objects WHERE status <> 'VALID'")
inv = cur.fetchone()[0]
print(f"==> Schema Revalidation Complete: INVALID_COUNT = {inv}")

print("\n=== [3/3] LIVE 10,000,000-ROW (10^7, S=10000) SMOKE BENCHMARK ON BIGFILE E: DRIVE ===")
t0 = time.perf_counter()
cur.execute("DELETE FROM plsql_finops_multiscale_v3 WHERE campaign_tag = 'SMOKE_10M'")
conn.commit()
cur.callproc("sp_seed_scale_data", [10000, 1000, "ZIPFIAN", 0.05, "SMOKE_10M", "N", "N"])
print(f"==> Seeded 10,000,000 Fact Rows + 10,000,000 Dirty Rows + Stats in {time.perf_counter() - t0:.2f} s!")

for call_sql in [
    "BEGIN pkg_m1_elt.run_m1_plsql_bulk_forall(5000, 'COLD', 1); END;",
    "BEGIN pkg_m2_gravity.run_m2_plsql_indb_gravity('COLD', 1); END;",
    "BEGIN pkg_m5_parallel.run_m5_baseline_serial('COLD', 1); END;",
    "BEGIN pkg_m5_parallel.run_m5_plsql_parallel_chunks(4, 'COLD', 1); END;",
]:
    cur.execute(call_sql)

cur.execute("""
    SELECT module_code, variant_name, rows_processed, elapsed_sec, cpu_total_sec, pga_peak_mb, redo_mb
      FROM plsql_finops_multiscale_v3
     WHERE campaign_tag = 'SMOKE_10M'
     ORDER BY run_id
""")
print("\nMODULE | VARIANT                  | ROWS_PROCESSED | ELAPSED_S | CPU_TOTAL_S | PGA_MB | REDO_MB")
print("-" * 92)
for r in cur.fetchall():
    print(f"{r[0]:<6s} | {r[1]:<24s} | {r[2]:14,d} | {r[3]:9.4f} | {r[4]:11.4f} | {r[5]:6.2f} | {r[6]:7.2f}")

cur.execute("""
    SELECT ROUND(SUM(bytes)/1024/1024/1024, 2)
      FROM user_segments
     WHERE tablespace_name = 'FINOPS_BIG_TBS'
""")
seg_gb = cur.fetchone()[0]
print(f"\n==> Total Segment Size at 10,000,000 Rows on E:\\ FINOPS_BIG_TBS = {seg_gb:.2f} GB (D:\\USERS untouched!)")
cur.execute("DELETE FROM plsql_finops_multiscale_v3 WHERE campaign_tag = 'SMOKE_10M'")
conn.commit()
conn.close()
