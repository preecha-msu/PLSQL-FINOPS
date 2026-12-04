SET DEFINE OFF
SET SCAN OFF
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 200
WHENEVER SQLERROR EXIT SQL.SQLCODE

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE plsql_finops_multiscale_v3 PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE plsql_finops_multiscale_v3 (
    run_id              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_tag        VARCHAR2(32)  NOT NULL,
    scale_factor        NUMBER(10)    NOT NULL CHECK (scale_factor > 0),
    skew_mode           VARCHAR2(16)  NOT NULL,
    dirty_rate          NUMBER(6,4)   NOT NULL CHECK (dirty_rate >= 0 AND dirty_rate <= 0.5),
    module_code         VARCHAR2(10)  NOT NULL,
    variant_name        VARCHAR2(40)  NOT NULL,
    cache_mode          VARCHAR2(10)  NOT NULL,
    rep_no              NUMBER(4)     NOT NULL,
    rows_processed      NUMBER(15)    NOT NULL CHECK (rows_processed > 0),
    elapsed_sec         NUMBER(15,6)  NOT NULL CHECK (elapsed_sec > 0),
    cpu_coord_sec       NUMBER(15,6)  NOT NULL CHECK (cpu_coord_sec >= 0),
    cpu_workers_sec     NUMBER(15,6)  DEFAULT 0 NOT NULL CHECK (cpu_workers_sec >= 0),
    cpu_total_sec       NUMBER(15,6)  NOT NULL CHECK (cpu_total_sec >= 0),
    pga_start_mb        NUMBER(12,4)  NOT NULL,
    pga_peak_mb         NUMBER(12,4)  NOT NULL,
    pga_delta_mb        NUMBER(12,4)  NOT NULL,
    logical_gets        NUMBER(18)    NOT NULL,
    physical_reads      NUMBER(18)    NOT NULL,
    redo_mb             NUMBER(14,4)  NOT NULL,
    egress_mb           NUMBER(14,4)  DEFAULT 0 NOT NULL,
    captured_utc        TIMESTAMP     DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL
);

-- Context configuration table (1 row) so each fresh isolated SQL*Plus session inherits active scale metadata automatically!
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE finops_active_context PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE finops_active_context (
    id                  NUMBER(1) PRIMARY KEY CHECK (id = 1),
    campaign_tag        VARCHAR2(32) NOT NULL,
    scale_factor        NUMBER(10)   NOT NULL,
    skew_mode           VARCHAR2(16) NOT NULL,
    dirty_rate          NUMBER(6,4)  NOT NULL,
    flush_shared_pool   CHAR(1)      DEFAULT 'N' NOT NULL CHECK (flush_shared_pool IN ('Y', 'N')),
    target_table        VARCHAR2(30) DEFAULT 'V3' NOT NULL CHECK (target_table IN ('V2', 'V3'))
);

INSERT INTO finops_active_context VALUES (1, 'MULTISCALE_7TIER', 1, 'ZIPFIAN', 0.05, 'N', 'V3');
COMMIT;

-- Upgrade PKG_FINOPS_TELEMETRY to read finops_active_context seamlessly across fresh OS sessions
CREATE OR REPLACE PACKAGE pkg_finops_telemetry AS
    PROCEDURE set_env_label(p_label IN VARCHAR2);
    PROCEDURE parity_gate_flush(p_cache_mode IN VARCHAR2);
    PROCEDURE start_probe(
        p_module_code  IN VARCHAR2,
        p_variant_name IN VARCHAR2,
        p_skew_mode    IN VARCHAR2 DEFAULT 'ZIPFIAN',
        p_cache_mode   IN VARCHAR2 DEFAULT 'COLD',
        p_rep_no       IN NUMBER   DEFAULT 1
    );
    PROCEDURE stop_and_log(
        p_rows_processed IN NUMBER,
        p_egress_bytes   IN NUMBER   DEFAULT 0,
        p_notes          IN VARCHAR2 DEFAULT NULL
    );
END pkg_finops_telemetry;
/

CREATE OR REPLACE PACKAGE BODY pkg_finops_telemetry AS
    g_env_label     VARCHAR2(32) := 'ONPREM_18C_EE';
    g_mod           VARCHAR2(16);
    g_var           VARCHAR2(40);
    g_skew          VARCHAR2(20);
    g_cache         VARCHAR2(10);
    g_rep           NUMBER;
    g_scale         NUMBER := 200;
    g_dirty         NUMBER := 0.05;
    g_flush_sp      CHAR(1) := 'N';
    g_tgt           VARCHAR2(30) := 'V3';
    g_ts_start      TIMESTAMP;
    g_cpu_start     NUMBER;
    g_pga_start     NUMBER;
    g_gets_start    NUMBER;
    g_preads_start  NUMBER;
    g_redo_start    NUMBER;
    g_max_job_logid NUMBER;

    FUNCTION get_mystat(p_name IN VARCHAR2) RETURN NUMBER IS
        v_val NUMBER := 0;
    BEGIN
        SELECT ms.value INTO v_val
          FROM sys.v_$mystat ms
          JOIN sys.v_$statname sn ON ms.statistic# = sn.statistic#
         WHERE sn.name = p_name;
        RETURN NVL(v_val, 0);
    END get_mystat;

    FUNCTION iv_to_sec(p_iv IN INTERVAL DAY TO SECOND) RETURN NUMBER IS
    BEGIN
        IF p_iv IS NULL THEN RETURN 0; END IF;
        RETURN EXTRACT(DAY FROM p_iv) * 86400
             + EXTRACT(HOUR FROM p_iv) * 3600
             + EXTRACT(MINUTE FROM p_iv) * 60
             + EXTRACT(SECOND FROM p_iv);
    END iv_to_sec;

    PROCEDURE set_env_label(p_label IN VARCHAR2) IS
    BEGIN
        g_env_label := SUBSTR(NVL(p_label, 'ONPREM_18C_EE'), 1, 32);
    END set_env_label;

    PROCEDURE parity_gate_flush(p_cache_mode IN VARCHAR2) IS
    BEGIN
        DBMS_SESSION.FREE_UNUSED_USER_MEMORY;
        IF UPPER(NVL(p_cache_mode, 'WARM')) = 'COLD' THEN
            EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH BUFFER_CACHE';
            IF g_flush_sp = 'Y' THEN
                EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH SHARED_POOL';
            END IF;
        END IF;
    END parity_gate_flush;

    PROCEDURE start_probe(
        p_module_code  IN VARCHAR2,
        p_variant_name IN VARCHAR2,
        p_skew_mode    IN VARCHAR2 DEFAULT 'ZIPFIAN',
        p_cache_mode   IN VARCHAR2 DEFAULT 'COLD',
        p_rep_no       IN NUMBER   DEFAULT 1
    ) IS
    BEGIN
        SELECT campaign_tag, scale_factor, skew_mode, dirty_rate, flush_shared_pool, target_table
          INTO g_env_label, g_scale, g_skew, g_dirty, g_flush_sp, g_tgt
          FROM finops_active_context
         WHERE id = 1;

        g_mod   := p_module_code;
        g_var   := p_variant_name;
        g_cache := UPPER(NVL(p_cache_mode, 'COLD'));
        g_rep   := NVL(p_rep_no, 1);

        parity_gate_flush(g_cache);

        SELECT NVL(MAX(log_id), 0)
          INTO g_max_job_logid
          FROM user_scheduler_job_run_details;

        g_pga_start    := get_mystat('session pga memory');
        g_cpu_start    := get_mystat('CPU used by this session');
        g_gets_start   := get_mystat('consistent gets') + get_mystat('db block gets');
        g_preads_start := get_mystat('physical reads');
        g_redo_start   := get_mystat('redo size');
        g_ts_start     := LOCALTIMESTAMP;
    END start_probe;

    PROCEDURE stop_and_log(
        p_rows_processed IN NUMBER,
        p_egress_bytes   IN NUMBER   DEFAULT 0,
        p_notes          IN VARCHAR2 DEFAULT NULL
    ) IS
        v_ts_end       TIMESTAMP := LOCALTIMESTAMP;
        v_elap_sec     NUMBER;
        v_cpu_coord    NUMBER;
        v_cpu_workers  NUMBER := 0;
        v_pga_peak_mb  NUMBER;
        v_pga_start_mb NUMBER;
        v_gets_delta   NUMBER;
        v_preads_delta NUMBER;
        v_redo_mb      NUMBER;
        v_rows_safe    NUMBER := GREATEST(NVL(p_rows_processed, 1), 1);
    BEGIN
        v_elap_sec     := GREATEST(iv_to_sec(v_ts_end - g_ts_start), 0.000001);
        v_cpu_coord    := GREATEST((get_mystat('CPU used by this session') - g_cpu_start) / 100.0, 0);
        v_pga_start_mb := g_pga_start / (1024.0 * 1024.0);
        v_pga_peak_mb  := get_mystat('session pga memory max') / (1024.0 * 1024.0);
        v_gets_delta   := GREATEST((get_mystat('consistent gets') + get_mystat('db block gets')) - g_gets_start, 0);
        v_preads_delta := GREATEST(get_mystat('physical reads') - g_preads_start, 0);
        v_redo_mb      := GREATEST(get_mystat('redo size') - g_redo_start, 0) / (1024.0 * 1024.0);

        IF g_mod = 'M5' AND g_var LIKE 'PLSQL_PARALLEL%' THEN
            SELECT NVL(SUM(
                       EXTRACT(DAY FROM cpu_used) * 86400 +
                       EXTRACT(HOUR FROM cpu_used) * 3600 +
                       EXTRACT(MINUTE FROM cpu_used) * 60 +
                       EXTRACT(SECOND FROM cpu_used)
                   ), 0)
              INTO v_cpu_workers
              FROM user_scheduler_job_run_details
             WHERE log_id > g_max_job_logid AND job_name LIKE 'TASK$_%';
        END IF;

        IF g_tgt = 'V3' THEN
            INSERT INTO plsql_finops_multiscale_v3 (
                campaign_tag, scale_factor, skew_mode, dirty_rate,
                module_code, variant_name, cache_mode, rep_no,
                rows_processed, elapsed_sec, cpu_coord_sec, cpu_workers_sec, cpu_total_sec,
                pga_start_mb, pga_peak_mb, pga_delta_mb,
                logical_gets, physical_reads, redo_mb, egress_mb
            ) VALUES (
                g_env_label, g_scale, g_skew, g_dirty,
                g_mod, g_var, g_cache, g_rep,
                v_rows_safe, v_elap_sec, v_cpu_coord, v_cpu_workers, (v_cpu_coord + v_cpu_workers),
                v_pga_start_mb, v_pga_peak_mb, GREATEST(v_pga_peak_mb - v_pga_start_mb, 0),
                v_gets_delta, v_preads_delta, v_redo_mb,
                GREATEST(NVL(p_egress_bytes, 0), 0) / (1024.0 * 1024.0)
            );
        ELSE
            INSERT INTO plsql_finops_telemetry_v2 (
                campaign_tag, module_code, variant_name, cache_mode, rep_no,
                rows_processed, elapsed_sec, cpu_coord_sec, cpu_workers_sec, cpu_total_sec,
                pga_start_mb, pga_peak_mb, pga_delta_mb,
                logical_gets, physical_reads, redo_mb, egress_mb
            ) VALUES (
                g_env_label, g_mod, g_var, g_cache, g_rep,
                v_rows_safe, v_elap_sec, v_cpu_coord, v_cpu_workers, (v_cpu_coord + v_cpu_workers),
                v_pga_start_mb, v_pga_peak_mb, GREATEST(v_pga_peak_mb - v_pga_start_mb, 0),
                v_gets_delta, v_preads_delta, v_redo_mb,
                GREATEST(NVL(p_egress_bytes, 0), 0) / (1024.0 * 1024.0)
            );
        END IF;
        COMMIT;
    END stop_and_log;
END pkg_finops_telemetry;
/
SHOW ERRORS;

-- Create Proportional Multi-Scale Generator for S = {1, 10, 30, 100, 300, 500, 1000} (Unclamped JSON & Exact Dirty Modulo)
CREATE OR REPLACE PROCEDURE sp_seed_scale_data(
    p_scale_factor    IN NUMBER,
    p_base_unit_rows  IN NUMBER   DEFAULT 1000,
    p_skew_mode       IN VARCHAR2 DEFAULT 'ZIPFIAN',
    p_dirty_rate      IN NUMBER   DEFAULT 0.05,
    p_campaign_tag    IN VARCHAR2 DEFAULT 'MULTISCALE_7TIER',
    p_flush_sp        IN VARCHAR2 DEFAULT 'N'
) IS
    v_rows       CONSTANT NUMBER := p_scale_factor * p_base_unit_rows;
    v_accounts   CONSTANT NUMBER := GREATEST(200, TRUNC(v_rows * 0.05));
    v_json_cnt   CONSTANT NUMBER := GREATEST(250, TRUNC(v_rows * 0.25));
    v_tail_start CONSTANT NUMBER := TRUNC(v_rows * (1 - 2 * p_dirty_rate));
    v_file       UTL_FILE.FILE_TYPE;
    v_buf        VARCHAR2(32000) := '';
    v_line       VARCHAR2(400);
    v_eol         CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)||CHR(10) ELSE CHR(10) END;
BEGIN
    IF p_scale_factor <= 0 OR p_base_unit_rows <= 0 THEN
        RAISE_APPLICATION_ERROR(-20010, 'Scale factor and base unit rows must be > 0');
    END IF;
    IF p_dirty_rate < 0 OR p_dirty_rate > 0.5 THEN
        RAISE_APPLICATION_ERROR(-20011, 'p_dirty_rate must be in [0, 0.5]');
    END IF;

    UPDATE finops_active_context
       SET campaign_tag      = p_campaign_tag,
           scale_factor      = p_scale_factor,
           skew_mode         = UPPER(p_skew_mode),
           dirty_rate        = p_dirty_rate,
           flush_shared_pool = UPPER(SUBSTR(NVL(p_flush_sp, 'N'), 1, 1)),
           target_table      = 'V3'
     WHERE id = 1;
    COMMIT;

    DBMS_RANDOM.SEED(42 + p_scale_factor);
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_master_accounts';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_src';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_dirty_src';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_ledger_m5';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_target_m1';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_clean_m4';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE err$_finops_fact_clean_m4';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_json_clob_stg';

    -- 1) Master Accounts (20 tx/account ratio preserved across all scales)
    INSERT /*+ APPEND */ INTO finops_master_accounts (acct_id, region_code, risk_tier, credit_limit, active_flag)
    SELECT rid,
           DECODE(MOD(rid, 5), 0, 'TH-BKK', 1, 'TH-KKN', 2, 'SG-SIN', 3, 'US-CENTRAL1', 'ASIA-SE1'),
           DECODE(MOD(rid, 4), 0, 'INSTITUTIONAL', 1, 'PLATINUM', 2, 'GOLD', 'STANDARD'),
           ROUND(20000 + MOD(rid * 7919, 980000), 2),
           'Y'
      FROM (
          SELECT (a.n - 1) * 1000 + b.n AS rid
            FROM (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= CEIL(v_accounts / 1000)) a
           CROSS JOIN (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 1000) b
           WHERE (a.n - 1) * 1000 + b.n <= v_accounts
      );
    COMMIT;

    -- 2) Fact Transactions (Zipfian vs. Uniform)
    INSERT /*+ APPEND */ INTO finops_fact_src (tx_id, acct_id, tx_type, amount, fee_rate, channel, anomaly_score, tx_ts)
    SELECT rid,
           CASE WHEN UPPER(p_skew_mode) = 'ZIPFIAN'
                THEN GREATEST(1, LEAST(v_accounts, TRUNC(POWER(DBMS_RANDOM.VALUE(0, 1), 2.8) * v_accounts) + 1))
                ELSE TRUNC(DBMS_RANDOM.VALUE(1, v_accounts + 0.9999))
           END,
           DECODE(MOD(rid, 4), 0, 'TRANSFER', 1, 'PAYMENT', 2, 'SETTLEMENT', 'FX_SWAP'),
           ROUND(DBMS_RANDOM.VALUE(25, 50000), 2),
           0.0125,
           DECODE(MOD(rid, 4), 0, 'MOBILE', 1, 'API_GW', 2, 'BRANCH', 'POS_QR'),
           CASE WHEN MOD(rid, 100) = 0 THEN ROUND(DBMS_RANDOM.VALUE(0.9200, 0.9999), 4)
                ELSE ROUND(DBMS_RANDOM.VALUE(0.0010, 0.8500), 4)
           END,
           TIMESTAMP '2026-12-01 00:00:00' + NUMTODSINTERVAL(MOD(rid, 86400), 'SECOND')
      FROM (
          SELECT (a.n - 1) * 1000 + b.n AS rid
            FROM (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= CEIL(v_rows / 1000)) a
           CROSS JOIN (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 1000) b
           WHERE (a.n - 1) * 1000 + b.n <= v_rows
      );
    COMMIT;

    -- 3) Exact Dirty + PII Stream (Exact p_dirty_rate * v_rows violations in late tail window)
    INSERT /*+ APPEND */ INTO finops_dirty_src (rec_id, acct_id, amount, national_id, email, card_pan)
    SELECT tx_id,
           acct_id,
           CASE WHEN p_dirty_rate > 0 AND tx_id > v_tail_start AND MOD(tx_id, 4) = 0
                THEN -ABS(amount)
                ELSE amount
           END,
           CASE WHEN p_dirty_rate > 0 AND tx_id > v_tail_start AND MOD(tx_id, 4) = 2
                THEN NULL
                ELSE '14401' || LPAD(MOD(tx_id, 100000000), 8, '0')
           END,
           'cust_' || acct_id || '@enterprise.co.th',
           '4532-7700-1234-' || LPAD(MOD(acct_id, 10000), 4, '0')
      FROM finops_fact_src;
    COMMIT;

    -- 4) Ledger Table for M5 Parallel Recalculation
    INSERT /*+ APPEND */ INTO finops_ledger_m5 (acct_id, region_code, tx_count, rolling_exposure, util_ratio, updated_tag)
    SELECT m.acct_id, m.region_code, COUNT(f.tx_id), NVL(SUM(f.amount), 0), 0, 'INIT'
      FROM finops_master_accounts m
      LEFT JOIN finops_fact_src f ON m.acct_id = f.acct_id
     GROUP BY m.acct_id, m.region_code;
    COMMIT;

    -- 5) Unclamped Buffered JSONL Writer (250 to 250,000+ docs)
    v_file := UTL_FILE.FOPEN('FINOPS_EXT_DIR', 'nested_events_lake.jsonl', 'wb', 32767);
    FOR i IN 1 .. v_json_cnt LOOP
        v_line := '{"event_id":' || i ||
                  ',"acct_id":' || (MOD(i * 37, v_accounts) + 1) ||
                  ',"device":{"os":"' || CASE WHEN MOD(i, 2) = 0 THEN 'Android' ELSE 'iOS' END || '"}' ||
                  ',"metrics":{"latency_ms":' || (15 + MOD(i * 13, 600)) || '}' ||
                  ',"items":[{"sku":"SKU-' || LPAD(MOD(i, 200), 4, '0') || '","qty":' || (MOD(i, 4) + 1) || ',"unit_price":125.50}]}' || v_eol;
        IF LENGTHB(v_buf) + LENGTHB(v_line) > 30000 THEN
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

    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_MASTER_ACCOUNTS');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_FACT_SRC');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_DIRTY_SRC');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_LEDGER_M5');
END sp_seed_scale_data;
/
SHOW ERRORS;

-- Upgrade PKG_M5_PARALLEL with Dynamic Chunk Sizing across all 7 scales
CREATE OR REPLACE PACKAGE BODY pkg_m5_parallel AS

    PROCEDURE recalc_chunk_range(p_start_id IN NUMBER, p_end_id IN NUMBER) IS
    BEGIN
        MERGE INTO finops_ledger_m5 tgt
        USING (
            SELECT m.acct_id,
                   m.credit_limit,
                   COUNT(f.tx_id) AS cnt_tx,
                   NVL(SUM(f.amount * (1 + f.fee_rate) * (1 + f.anomaly_score * 0.25)), 0) AS risk_exp
              FROM finops_master_accounts m
              LEFT JOIN finops_fact_src f ON m.acct_id = f.acct_id
             WHERE m.acct_id BETWEEN p_start_id AND p_end_id
             GROUP BY m.acct_id, m.credit_limit
        ) src
        ON (tgt.acct_id = src.acct_id)
        WHEN MATCHED THEN UPDATE SET
            tgt.tx_count         = src.cnt_tx,
            tgt.rolling_exposure = ROUND(src.risk_exp, 2),
            tgt.util_ratio       = ROUND(src.risk_exp / GREATEST(src.credit_limit, 1), 4),
            tgt.updated_tag      = 'FINOPS_RECALC';
    END recalc_chunk_range;

    PROCEDURE run_m5_baseline_serial(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_max_id   NUMBER;
        v_fact_cnt NUMBER;
    BEGIN
        SELECT MAX(acct_id) INTO v_max_id FROM finops_ledger_m5;
        SELECT COUNT(*) INTO v_fact_cnt FROM finops_fact_src;

        pkg_finops_telemetry.start_probe('M5', 'BASELINE_SERIAL_BATCH', 'ZIPFIAN', p_cache, p_rep);
        recalc_chunk_range(1, v_max_id);
        COMMIT;
        pkg_finops_telemetry.stop_and_log(v_fact_cnt, 0, 'Serial single-session recalculation');
    END run_m5_baseline_serial;

    PROCEDURE run_m5_plsql_parallel_chunks(p_dop IN NUMBER DEFAULT 4, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_task_name  CONSTANT VARCHAR2(30) := 'FINOPS_M5_PILOT_TASK';
        v_sql_stmt   VARCHAR2(500);
        v_fact_cnt   NUMBER;
        v_acct_cnt   NUMBER;
        v_chunk_sz   NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_fact_cnt FROM finops_fact_src;
        SELECT COUNT(*) INTO v_acct_cnt FROM finops_ledger_m5;
        v_chunk_sz := GREATEST(25, CEIL(v_acct_cnt / (4 * GREATEST(p_dop, 1))));

        BEGIN
            DBMS_PARALLEL_EXECUTE.DROP_TASK(v_task_name);
        EXCEPTION
            WHEN OTHERS THEN NULL;
        END;

        pkg_finops_telemetry.start_probe('M5', 'PLSQL_PARALLEL_DOP_' || p_dop, 'ZIPFIAN', p_cache, p_rep);

        DBMS_PARALLEL_EXECUTE.CREATE_TASK(task_name => v_task_name);
        DBMS_PARALLEL_EXECUTE.CREATE_CHUNKS_BY_NUMBER_COL(
            task_name    => v_task_name,
            table_owner  => USER,
            table_name   => 'FINOPS_LEDGER_M5',
            table_column => 'ACCT_ID',
            chunk_size   => v_chunk_sz
        );

        v_sql_stmt := 'BEGIN pkg_m5_parallel.recalc_chunk_range(:start_id, :end_id); END;';
        DBMS_PARALLEL_EXECUTE.RUN_TASK(
            task_name      => v_task_name,
            sql_stmt       => v_sql_stmt,
            language_flag  => DBMS_SQL.NATIVE,
            parallel_level => p_dop
        );

        pkg_finops_telemetry.stop_and_log(v_fact_cnt, 0, 'DBMS_PARALLEL_EXECUTE DOP=' || p_dop || ' CHUNK=' || v_chunk_sz);
    END run_m5_plsql_parallel_chunks;

END pkg_m5_parallel;
/
SHOW ERRORS;

-- Recompile M1..M4 bodies so package state stays valid
ALTER PACKAGE pkg_m1_elt COMPILE BODY;
ALTER PACKAGE pkg_m2_gravity COMPILE BODY;
ALTER PACKAGE pkg_m3_json COMPILE BODY;
ALTER PACKAGE pkg_m4_gov COMPILE BODY;

-- Smoke Test Verification on Scale s=1 (1,000 rows) and s=10 (10,000 rows)
EXEC sp_seed_scale_data(1, 1000, 'ZIPFIAN', 0.05, 'SMOKE_VERIFY', 'N');
EXEC pkg_m3_json.run_m3_plsql_ext_jsontable('WARM', 1);
EXEC pkg_m4_gov.run_m4_plsql_errlog_redact('WARM', 1);
SELECT 1 AS scale_s,
       (SELECT COUNT(*) FROM finops_fact_src) AS fact_rows,
       (SELECT COUNT(*) FROM finops_master_accounts) AS acct_rows,
       (SELECT rows_processed FROM plsql_finops_multiscale_v3 WHERE module_code='M3' AND scale_factor=1) AS json_docs,
       (SELECT COUNT(*) FROM err$_finops_fact_clean_m4) AS quarantined_dirty_rows
  FROM dual;

EXEC sp_seed_scale_data(10, 1000, 'ZIPFIAN', 0.05, 'SMOKE_VERIFY', 'N');
EXEC pkg_m3_json.run_m3_plsql_ext_jsontable('WARM', 1);
EXEC pkg_m4_gov.run_m4_plsql_errlog_redact('WARM', 1);
SELECT 10 AS scale_s,
       (SELECT COUNT(*) FROM finops_fact_src) AS fact_rows,
       (SELECT COUNT(*) FROM finops_master_accounts) AS acct_rows,
       (SELECT rows_processed FROM plsql_finops_multiscale_v3 WHERE module_code='M3' AND scale_factor=10) AS json_docs,
       (SELECT COUNT(*) FROM err$_finops_fact_clean_m4) AS quarantined_dirty_rows
  FROM dual;

TRUNCATE TABLE plsql_finops_multiscale_v3;
PROMPT === PRESERVED 260-RUN BASELINE TABLE CHECK ===
SELECT COUNT(*) AS preserved_v2_rows FROM plsql_finops_telemetry_v2;
EXIT;