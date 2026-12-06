SET DEFINE OFF
SET SCAN OFF
SET VERIFY OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- 1) Clean Reset of Partial Objects in GCE ORCLPDB1 (Safe for External & Heap Tables)
BEGIN
    FOR r IN (SELECT view_name FROM user_views) LOOP
        EXECUTE IMMEDIATE 'DROP VIEW "' || r.view_name || '"';
    END LOOP;
    FOR r IN (SELECT table_name FROM user_external_tables) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE "' || r.table_name || '"';
    END LOOP;
    FOR r IN (SELECT table_name FROM user_tables WHERE table_name NOT IN (SELECT table_name FROM user_external_tables)) LOOP
        BEGIN
            EXECUTE IMMEDIATE 'DROP TABLE "' || r.table_name || '" CASCADE CONSTRAINTS PURGE';
        EXCEPTION WHEN OTHERS THEN NULL;
        END;
    END LOOP;
    FOR r IN (SELECT type_name FROM user_types WHERE typecode = 'COLLECTION') LOOP
        BEGIN EXECUTE IMMEDIATE 'DROP TYPE "' || r.type_name || '" FORCE'; EXCEPTION WHEN OTHERS THEN NULL; END;
    END LOOP;
    FOR r IN (SELECT type_name FROM user_types WHERE typecode = 'OBJECT') LOOP
        BEGIN EXECUTE IMMEDIATE 'DROP TYPE "' || r.type_name || '" FORCE'; EXCEPTION WHEN OTHERS THEN NULL; END;
    END LOOP;
END;
/

-- 2) Exact SQL Types from itmsu
CREATE OR REPLACE TYPE t_m1_fact_obj AS OBJECT (
    tx_id        NUMBER,
    acct_id      NUMBER,
    net_amount   NUMBER(14,2),
    risk_band    VARCHAR2(12),
    processed_ts TIMESTAMP
);
/
SHOW ERRORS;

CREATE OR REPLACE TYPE t_m1_fact_tab AS TABLE OF t_m1_fact_obj;
/
SHOW ERRORS;

-- 3) Exact Relational Tables from itmsu
CREATE TABLE "FINOPS_ACTIVE_CONTEXT" 
   (	"ID" NUMBER(1,0), 
	"CAMPAIGN_TAG" VARCHAR2(32) NOT NULL ENABLE, 
	"SCALE_FACTOR" NUMBER(10,0) NOT NULL ENABLE, 
	"SKEW_MODE" VARCHAR2(16) NOT NULL ENABLE, 
	"DIRTY_RATE" NUMBER(6,4) NOT NULL ENABLE, 
	"FLUSH_SHARED_POOL" CHAR(1) DEFAULT 'N' NOT NULL ENABLE, 
	"TARGET_TABLE" VARCHAR2(30) DEFAULT 'V3' NOT NULL ENABLE, 
	 CHECK (id = 1) ENABLE, 
	 CHECK (flush_shared_pool IN ('Y', 'N')) ENABLE, 
	 CHECK (target_table IN ('V2', 'V3')) ENABLE, 
	 PRIMARY KEY ("ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "FINOPS_DIRTY_SRC" 
   (	"REC_ID" NUMBER, 
	"ACCT_ID" NUMBER, 
	"AMOUNT" NUMBER(14,2), 
	"NATIONAL_ID" VARCHAR2(20), 
	"EMAIL" VARCHAR2(80), 
	"CARD_PAN" VARCHAR2(24)
   ) ;

CREATE TABLE "FINOPS_FACT_CLEAN_M4" 
   (	"REC_ID" NUMBER, 
	"ACCT_ID" NUMBER NOT NULL ENABLE, 
	"AMOUNT" NUMBER(14,2), 
	"NATIONAL_ID" VARCHAR2(20) NOT NULL ENABLE, 
	"EMAIL" VARCHAR2(80), 
	"CARD_PAN" VARCHAR2(24), 
	 CONSTRAINT "CHK_M4_POS_AMT" CHECK (amount > 0) ENABLE, 
	 PRIMARY KEY ("REC_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "FINOPS_FACT_SRC" 
   (	"TX_ID" NUMBER, 
	"ACCT_ID" NUMBER NOT NULL ENABLE, 
	"TX_TYPE" VARCHAR2(16) NOT NULL ENABLE, 
	"AMOUNT" NUMBER(14,2) NOT NULL ENABLE, 
	"FEE_RATE" NUMBER(6,4) NOT NULL ENABLE, 
	"CHANNEL" VARCHAR2(16) NOT NULL ENABLE, 
	"ANOMALY_SCORE" NUMBER(6,4) NOT NULL ENABLE, 
	"TX_TS" TIMESTAMP (6) NOT NULL ENABLE, 
	 PRIMARY KEY ("TX_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "FINOPS_FACT_TARGET_M1" 
   (	"TX_ID" NUMBER, 
	"ACCT_ID" NUMBER, 
	"NET_AMOUNT" NUMBER(14,2), 
	"RISK_BAND" VARCHAR2(12), 
	"PROCESSED_TS" TIMESTAMP (6)
   ) ;

CREATE TABLE "FINOPS_JSON_CLOB_STG" 
   (	"DOC_ID" NUMBER, 
	"JSON_DOC" CLOB, 
	 CHECK (json_doc IS JSON) ENABLE
   ) ;

CREATE TABLE "FINOPS_LEDGER_M5" 
   (	"ACCT_ID" NUMBER, 
	"REGION_CODE" VARCHAR2(16), 
	"TX_COUNT" NUMBER, 
	"ROLLING_EXPOSURE" NUMBER(18,2), 
	"UTIL_RATIO" NUMBER(10,4), 
	"UPDATED_TAG" VARCHAR2(24), 
	 PRIMARY KEY ("ACCT_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "FINOPS_M2_SUMMARY" 
   (	"REGION_CODE" VARCHAR2(16), 
	"RISK_TIER" VARCHAR2(16), 
	"FLAGGED_CNT" NUMBER, 
	"FLAGGED_VOLUME" NUMBER(18,2)
   ) ;

CREATE TABLE "FINOPS_M3_SUMMARY" 
   (	"REGION_CODE" VARCHAR2(16), 
	"OS_FAMILY" VARCHAR2(16), 
	"ORDER_LINES" NUMBER, 
	"GROSS_SALES" NUMBER(18,2)
   ) ;

CREATE TABLE "FINOPS_MASTER_ACCOUNTS" 
   (	"ACCT_ID" NUMBER, 
	"REGION_CODE" VARCHAR2(16) NOT NULL ENABLE, 
	"RISK_TIER" VARCHAR2(16) NOT NULL ENABLE, 
	"CREDIT_LIMIT" NUMBER(14,2) NOT NULL ENABLE, 
	"ACTIVE_FLAG" CHAR(1) DEFAULT 'Y', 
	 PRIMARY KEY ("ACCT_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "PLSQL_FINOPS_MULTISCALE_V3" 
   (	"RUN_ID" NUMBER GENERATED ALWAYS AS IDENTITY MINVALUE 1 MAXVALUE 9999999999999999999999999999 INCREMENT BY 1 START WITH 1 CACHE 20 NOORDER  NOCYCLE  NOKEEP  NOSCALE  NOT NULL ENABLE, 
	"CAMPAIGN_TAG" VARCHAR2(32) NOT NULL ENABLE, 
	"SCALE_FACTOR" NUMBER(10,0) NOT NULL ENABLE, 
	"SKEW_MODE" VARCHAR2(16) NOT NULL ENABLE, 
	"DIRTY_RATE" NUMBER(6,4) NOT NULL ENABLE, 
	"MODULE_CODE" VARCHAR2(10) NOT NULL ENABLE, 
	"VARIANT_NAME" VARCHAR2(40) NOT NULL ENABLE, 
	"CACHE_MODE" VARCHAR2(10) NOT NULL ENABLE, 
	"REP_NO" NUMBER(4,0) NOT NULL ENABLE, 
	"ROWS_PROCESSED" NUMBER(15,0) NOT NULL ENABLE, 
	"ELAPSED_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"CPU_COORD_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"CPU_WORKERS_SEC" NUMBER(15,6) DEFAULT 0 NOT NULL ENABLE, 
	"CPU_TOTAL_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"PGA_START_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"PGA_PEAK_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"PGA_DELTA_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"LOGICAL_GETS" NUMBER(18,0) NOT NULL ENABLE, 
	"PHYSICAL_READS" NUMBER(18,0) NOT NULL ENABLE, 
	"REDO_MB" NUMBER(14,4) NOT NULL ENABLE, 
	"EGRESS_MB" NUMBER(14,4) DEFAULT 0 NOT NULL ENABLE, 
	"CAPTURED_UTC" TIMESTAMP (6) DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL ENABLE, 
	 CHECK (scale_factor > 0) ENABLE, 
	 CHECK (dirty_rate >= 0 AND dirty_rate <= 0.5) ENABLE, 
	 CHECK (rows_processed > 0) ENABLE, 
	 CHECK (elapsed_sec > 0) ENABLE, 
	 CHECK (cpu_coord_sec >= 0) ENABLE, 
	 CHECK (cpu_workers_sec >= 0) ENABLE, 
	 CHECK (cpu_total_sec >= 0) ENABLE, 
	 PRIMARY KEY ("RUN_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "PLSQL_FINOPS_TELEMETRY_LOG" 
   (	"RUN_ID" NUMBER GENERATED ALWAYS AS IDENTITY MINVALUE 1 MAXVALUE 9999999999999999999999999999 INCREMENT BY 1 START WITH 1 CACHE 20 NOORDER  NOCYCLE  NOKEEP  NOSCALE  NOT NULL ENABLE, 
	"ENV_LABEL" VARCHAR2(24) DEFAULT 'ON_PREM_OR_GCE', 
	"MODULE_CODE" VARCHAR2(12) NOT NULL ENABLE, 
	"VARIANT_NAME" VARCHAR2(36) NOT NULL ENABLE, 
	"SKEW_MODE" VARCHAR2(16) DEFAULT 'ZIPFIAN', 
	"CACHE_MODE" VARCHAR2(10) NOT NULL ENABLE, 
	"REPETITION_NO" NUMBER DEFAULT 1, 
	"ROWS_PROCESSED" NUMBER DEFAULT 0, 
	"ELAPSED_SEC" NUMBER(12,4) NOT NULL ENABLE, 
	"CPU_SEC" NUMBER(12,4) NOT NULL ENABLE, 
	"PGA_DELTA_MB" NUMBER(12,3) NOT NULL ENABLE, 
	"PGA_PEAK_MB" NUMBER(12,3) NOT NULL ENABLE, 
	"LOGICAL_GETS" NUMBER NOT NULL ENABLE, 
	"PHYSICAL_READS" NUMBER NOT NULL ENABLE, 
	"REDO_SIZE_MB" NUMBER(12,3) NOT NULL ENABLE, 
	"EGRESS_BYTES_EST" NUMBER DEFAULT 0, 
	"NOTES" VARCHAR2(200), 
	"CAPTURED_AT" TIMESTAMP (6) DEFAULT SYSTIMESTAMP, 
	 PRIMARY KEY ("RUN_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE "PLSQL_FINOPS_TELEMETRY_V2" 
   (	"RUN_ID" NUMBER GENERATED ALWAYS AS IDENTITY MINVALUE 1 MAXVALUE 9999999999999999999999999999 INCREMENT BY 1 START WITH 1 CACHE 20 NOORDER  NOCYCLE  NOKEEP  NOSCALE  NOT NULL ENABLE, 
	"CAMPAIGN_TAG" VARCHAR2(32) NOT NULL ENABLE, 
	"MODULE_CODE" VARCHAR2(10) NOT NULL ENABLE, 
	"VARIANT_NAME" VARCHAR2(40) NOT NULL ENABLE, 
	"CACHE_MODE" VARCHAR2(10) NOT NULL ENABLE, 
	"REP_NO" NUMBER(4,0) NOT NULL ENABLE, 
	"ROWS_PROCESSED" NUMBER(15,0) NOT NULL ENABLE, 
	"ELAPSED_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"CPU_COORD_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"CPU_WORKERS_SEC" NUMBER(15,6) DEFAULT 0 NOT NULL ENABLE, 
	"CPU_TOTAL_SEC" NUMBER(15,6) NOT NULL ENABLE, 
	"PGA_START_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"PGA_PEAK_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"PGA_DELTA_MB" NUMBER(12,4) NOT NULL ENABLE, 
	"LOGICAL_GETS" NUMBER(18,0) NOT NULL ENABLE, 
	"PHYSICAL_READS" NUMBER(18,0) NOT NULL ENABLE, 
	"REDO_MB" NUMBER(14,4) NOT NULL ENABLE, 
	"EGRESS_MB" NUMBER(14,4) DEFAULT 0 NOT NULL ENABLE, 
	"CAPTURED_UTC" TIMESTAMP (6) DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL ENABLE, 
	 CHECK (rows_processed > 0) ENABLE, 
	 CHECK (elapsed_sec > 0) ENABLE, 
	 CHECK (cpu_coord_sec >= 0) ENABLE, 
	 CHECK (cpu_workers_sec >= 0) ENABLE, 
	 CHECK (cpu_total_sec >= 0) ENABLE, 
	 PRIMARY KEY ("RUN_ID")
  USING INDEX  ENABLE
   ) ;

CREATE TABLE finops_ext_json_lake (
    json_line VARCHAR2(4000)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY finops_ext_dir
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        NOBADFILE NODISCARDFILE NOLOGFILE
        FIELDS (json_line CHAR(4000))
    )
    LOCATION ('nested_events_lake.jsonl')
) REJECT LIMIT UNLIMITED;

CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id);

BEGIN
    DBMS_ERRLOG.CREATE_ERROR_LOG(dml_table_name => 'FINOPS_FACT_CLEAN_M4');
END;
/

INSERT INTO finops_active_context VALUES (1, 'GCP_LIVE_7TIER', 1, 'ZIPFIAN', 0.05, 'N', 'V3');
COMMIT;

-- 4) Exact Views from itmsu
CREATE OR REPLACE VIEW "VW_FINOPS_M4_REDACTED" AS
SELECT rec_id,
       acct_id,
       amount,
       'XXXXXXXXX' || SUBSTR(national_id, -4) AS national_id_masked,
       REGEXP_REPLACE(email, '(^.).*(@.*$)', '\1***\2') AS email_masked,
       'XXXX-XXXX-XXXX-' || SUBSTR(card_pan, -4) AS card_pan_masked
  FROM finops_fact_clean_m4
/

-- 5) Exact Procedures (OS-Aware JSONL Newline)
CREATE OR REPLACE PROCEDURE sp_seed_pilot_data(
    p_rows       IN NUMBER   DEFAULT 200000,
    p_skew_mode  IN VARCHAR2 DEFAULT 'ZIPFIAN',
    p_dirty_rate IN NUMBER   DEFAULT 0.05
) IS
    v_accounts CONSTANT NUMBER := 10000;
    v_json_cnt CONSTANT NUMBER := GREATEST(TRUNC(p_rows / 4), 10000);
    v_file     UTL_FILE.FILE_TYPE;
BEGIN
    DBMS_RANDOM.SEED(42);
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_master_accounts';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_src';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_dirty_src';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_ledger_m5';

    INSERT /*+ APPEND */ INTO finops_master_accounts (acct_id, region_code, risk_tier, credit_limit, active_flag)
    SELECT LEVEL,
           DECODE(MOD(LEVEL, 5), 0, 'TH-BKK', 1, 'TH-KKN', 2, 'SG-SIN', 3, 'US-CENTRAL1', 'ASIA-SE1'),
           DECODE(MOD(LEVEL, 4), 0, 'INSTITUTIONAL', 1, 'PLATINUM', 2, 'GOLD', 'STANDARD'),
           ROUND(20000 + MOD(LEVEL * 7919, 980000), 2),
           'Y'
      FROM dual CONNECT BY LEVEL <= v_accounts;
    COMMIT;

    -- Populate Fact Source (Power-law / Zipfian hot-key skew vs Uniform)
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
            FROM (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= CEIL(p_rows / 1000)) a
           CROSS JOIN (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 1000) b
           WHERE (a.n - 1) * 1000 + b.n <= p_rows
      );
    COMMIT;

    -- Populate Dirty + PII Stream (Dirty records placed in final 15% window to trigger realistic late batch failure)
    INSERT /*+ APPEND */ INTO finops_dirty_src (rec_id, acct_id, amount, national_id, email, card_pan)
    SELECT tx_id,
           acct_id,
           CASE WHEN tx_id > p_rows * 0.85 AND MOD(tx_id, TRUNC(1 / GREATEST(p_dirty_rate, 0.01))) = 0
                THEN -ABS(amount)
                ELSE amount
           END,
           CASE WHEN tx_id > p_rows * 0.90 AND MOD(tx_id, 29) = 0
                THEN NULL
                ELSE '14401' || LPAD(MOD(tx_id, 100000000), 8, '0')
           END,
           'cust_' || acct_id || '@enterprise.co.th',
           '4532-7700-1234-' || LPAD(MOD(acct_id, 10000), 4, '0')
      FROM finops_fact_src;
    COMMIT;

    -- Populate Ledger Table for M5 Parallel Recalculation
    INSERT /*+ APPEND */ INTO finops_ledger_m5 (acct_id, region_code, tx_count, rolling_exposure, util_ratio, updated_tag)
    SELECT m.acct_id, m.region_code, COUNT(f.tx_id), NVL(SUM(f.amount), 0), 0, 'INIT'
      FROM finops_master_accounts m
      LEFT JOIN finops_fact_src f ON m.acct_id = f.acct_id
     GROUP BY m.acct_id, m.region_code;
    COMMIT;

    -- Ensure nested_events_lake.jsonl exists in FINOPS_EXT_DIR for M3 External Table
    BEGIN
        v_file := UTL_FILE.FOPEN('FINOPS_EXT_DIR', 'nested_events_lake.jsonl', 'W', 32767);
        FOR i IN 1 .. LEAST(v_json_cnt, 50000) LOOP
            UTL_FILE.PUT_LINE(
                v_file,
                '{"event_id":' || i ||
                ',"acct_id":' || (MOD(i * 37, v_accounts) + 1) ||
                ',"device":{"os":"' || CASE WHEN MOD(i, 2) = 0 THEN 'Android' ELSE 'iOS' END || '"}' ||
                ',"metrics":{"latency_ms":' || (15 + MOD(i * 13, 600)) || '}' ||
                ',"items":[{"sku":"SKU-' || LPAD(MOD(i, 200), 4, '0') || '","qty":' || (MOD(i, 4) + 1) || ',"unit_price":125.50}]}'
            );
        END LOOP;
        UTL_FILE.FCLOSE(v_file);
    EXCEPTION
        WHEN OTHERS THEN
            IF UTL_FILE.IS_OPEN(v_file) THEN UTL_FILE.FCLOSE(v_file); END IF;
    END;

    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_MASTER_ACCOUNTS');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_FACT_SRC');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_LEDGER_M5');
END sp_seed_pilot_data;
/
SHOW ERRORS;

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
    v_eol        CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)||CHR(10) ELSE CHR(10) END;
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

-- 6) All Package Specifications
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
SHOW ERRORS;

CREATE OR REPLACE PACKAGE pkg_m1_elt AS
    TYPE t_src_cur IS REF CURSOR RETURN finops_fact_src%ROWTYPE;

    FUNCTION tf_stream_transform(p_cur IN t_src_cur)
        RETURN t_m1_fact_tab PIPELINED;

    PROCEDURE run_m1_baseline_rowloop(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m1_plsql_bulk_forall(p_limit IN NUMBER DEFAULT 5000, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m1_plsql_pipelined(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m1_elt;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE pkg_m2_gravity AS
    PROCEDURE run_m2_baseline_sim_egress(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m2_plsql_indb_gravity(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m2_gravity;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE pkg_m3_json AS
    PROCEDURE run_m3_baseline_clob_staging(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m3_plsql_ext_jsontable(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m3_json;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE pkg_m4_gov AS
    PROCEDURE run_m4_baseline_abort_rerun(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m4_plsql_errlog_redact(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m4_gov;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE pkg_m5_parallel AS
    PROCEDURE recalc_chunk_range(p_start_id IN NUMBER, p_end_id IN NUMBER);
    PROCEDURE run_m5_baseline_serial(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m5_plsql_parallel_chunks(p_dop IN NUMBER DEFAULT 4, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m5_parallel;
/
SHOW ERRORS;

-- 7) All Package Bodies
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

CREATE OR REPLACE PACKAGE BODY pkg_m1_elt AS

    FUNCTION tf_stream_transform(p_cur IN t_src_cur)
        RETURN t_m1_fact_tab PIPELINED
    IS
        TYPE t_src_arr IS TABLE OF finops_fact_src%ROWTYPE;
        l_rows t_src_arr;
        v_band VARCHAR2(12);
    BEGIN
        LOOP
            FETCH p_cur BULK COLLECT INTO l_rows LIMIT 2000;
            EXIT WHEN l_rows.COUNT = 0;
            FOR i IN 1 .. l_rows.COUNT LOOP
                v_band := CASE
                    WHEN l_rows(i).anomaly_score >= 0.92 THEN 'CRITICAL'
                    WHEN l_rows(i).amount >= 25000 THEN 'HIGH'
                    ELSE 'NORMAL'
                END;
                PIPE ROW (t_m1_fact_obj(
                    l_rows(i).tx_id,
                    l_rows(i).acct_id,
                    ROUND(l_rows(i).amount * (1 - l_rows(i).fee_rate), 2),
                    v_band,
                    l_rows(i).tx_ts
                ));
            END LOOP;
        END LOOP;
        CLOSE p_cur;
        RETURN;
    END tf_stream_transform;

    PROCEDURE run_m1_baseline_rowloop(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_cnt  NUMBER := 0;
        v_band VARCHAR2(12);
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_target_m1';
        pkg_finops_telemetry.start_probe('M1', 'BASELINE_ROW_LOOP', 'ZIPFIAN', p_cache, p_rep);

        FOR r IN (SELECT tx_id, acct_id, amount, fee_rate, anomaly_score, tx_ts FROM finops_fact_src) LOOP
            v_band := CASE
                WHEN r.anomaly_score >= 0.92 THEN 'CRITICAL'
                WHEN r.amount >= 25000 THEN 'HIGH'
                ELSE 'NORMAL'
            END;
            INSERT INTO finops_fact_target_m1 (tx_id, acct_id, net_amount, risk_band, processed_ts)
            VALUES (r.tx_id, r.acct_id, ROUND(r.amount * (1 - r.fee_rate), 2), v_band, r.tx_ts);
            v_cnt := v_cnt + 1;
        END LOOP;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_cnt, 0, 'Row-by-row SQL/PLSQL context switching');
    END run_m1_baseline_rowloop;

    PROCEDURE run_m1_plsql_bulk_forall(p_limit IN NUMBER DEFAULT 5000, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        CURSOR c_src IS
            SELECT tx_id, acct_id, amount, fee_rate, anomaly_score, tx_ts FROM finops_fact_src;
        TYPE t_src_batch IS TABLE OF c_src%ROWTYPE;
        TYPE t_tgt_batch IS TABLE OF finops_fact_target_m1%ROWTYPE;
        l_src t_src_batch;
        l_tgt t_tgt_batch;
        v_cnt NUMBER := 0;
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_target_m1';
        pkg_finops_telemetry.start_probe('M1', 'PLSQL_BULK_' || p_limit, 'ZIPFIAN', p_cache, p_rep);

        OPEN c_src;
        LOOP
            FETCH c_src BULK COLLECT INTO l_src LIMIT p_limit;
            EXIT WHEN l_src.COUNT = 0;
            l_tgt := t_tgt_batch();
            l_tgt.EXTEND(l_src.COUNT);

            FOR i IN 1 .. l_src.COUNT LOOP
                l_tgt(i).tx_id        := l_src(i).tx_id;
                l_tgt(i).acct_id      := l_src(i).acct_id;
                l_tgt(i).net_amount   := ROUND(l_src(i).amount * (1 - l_src(i).fee_rate), 2);
                l_tgt(i).risk_band    := CASE
                    WHEN l_src(i).anomaly_score >= 0.92 THEN 'CRITICAL'
                    WHEN l_src(i).amount >= 25000 THEN 'HIGH'
                    ELSE 'NORMAL'
                END;
                l_tgt(i).processed_ts := l_src(i).tx_ts;
            END LOOP;

            FORALL i IN 1 .. l_tgt.COUNT
                INSERT INTO finops_fact_target_m1 VALUES l_tgt(i);

            v_cnt := v_cnt + l_tgt.COUNT;
        END LOOP;
        CLOSE c_src;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_cnt, 0, 'BULK COLLECT + FORALL LIMIT=' || p_limit);
    END run_m1_plsql_bulk_forall;

    PROCEDURE run_m1_plsql_pipelined(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_cnt NUMBER := 0;
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_target_m1';
        pkg_finops_telemetry.start_probe('M1', 'PLSQL_PIPELINED', 'ZIPFIAN', p_cache, p_rep);

        INSERT /*+ APPEND */ INTO finops_fact_target_m1 (tx_id, acct_id, net_amount, risk_band, processed_ts)
        SELECT tx_id, acct_id, net_amount, risk_band, processed_ts
          FROM TABLE(pkg_m1_elt.tf_stream_transform(CURSOR(SELECT * FROM finops_fact_src)));
        v_cnt := SQL%ROWCOUNT;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_cnt, 0, 'Streaming Pipelined Table Function');
    END run_m1_plsql_pipelined;

END pkg_m1_elt;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE BODY pkg_m2_gravity AS

    -- Standalone SQL*Plus simulation of full-table wire serialization to external App/Spark node
    PROCEDURE run_m2_baseline_sim_egress(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        CURSOR c_raw IS
            SELECT f.tx_id, f.acct_id, f.tx_type, f.amount, f.fee_rate, f.channel, f.anomaly_score,
                   m.region_code, m.risk_tier
              FROM finops_fact_src f
              JOIN finops_master_accounts m ON f.acct_id = m.acct_id;
        TYPE t_raw IS TABLE OF c_raw%ROWTYPE;
        l_batch       t_raw;
        v_total_rows  NUMBER := 0;
        v_kept_rows   NUMBER := 0;
        v_wire_bytes  NUMBER := 0;
    BEGIN
        pkg_finops_telemetry.start_probe('M2', 'BASELINE_RAW_EGRESS', 'ZIPFIAN', p_cache, p_rep);
        OPEN c_raw;
        LOOP
            FETCH c_raw BULK COLLECT INTO l_batch LIMIT 5000;
            EXIT WHEN l_batch.COUNT = 0;
            FOR i IN 1 .. l_batch.COUNT LOOP
                v_total_rows := v_total_rows + 1;
                v_wire_bytes := v_wire_bytes + 94; -- Uncompressed tuple wire payload bytes
                IF l_batch(i).anomaly_score >= 0.92 THEN
                    v_kept_rows := v_kept_rows + 1;
                END IF;
            END LOOP;
        END LOOP;
        CLOSE c_raw;
        pkg_finops_telemetry.stop_and_log(v_total_rows, v_wire_bytes, '100% raw egress; kept=' || v_kept_rows);
    END run_m2_baseline_sim_egress;

    -- Co-located In-DB PL/SQL filtering  aggregation (only ~1% summary leaves DB)
    PROCEDURE run_m2_plsql_indb_gravity(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_src_rows NUMBER;
        v_out_rows NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_src_rows FROM finops_fact_src;
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m2_summary';

        pkg_finops_telemetry.start_probe('M2', 'PLSQL_INDB_GRAVITY', 'ZIPFIAN', p_cache, p_rep);

        INSERT INTO finops_m2_summary (region_code, risk_tier, flagged_cnt, flagged_volume)
        SELECT m.region_code,
               m.risk_tier,
               COUNT(*),
               SUM(ROUND(f.amount * (1 + f.fee_rate), 2))
          FROM finops_fact_src f
          JOIN finops_master_accounts m ON f.acct_id = m.acct_id
         WHERE f.anomaly_score >= 0.92
           AND m.active_flag = 'Y'
         GROUP BY m.region_code, m.risk_tier;

        v_out_rows := SQL%ROWCOUNT;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_src_rows, v_out_rows * 64, 'In-DB 99% filtered; summary_rows=' || v_out_rows);
    END run_m2_plsql_indb_gravity;

END pkg_m2_gravity;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE BODY pkg_m3_json AS

    PROCEDURE run_m3_baseline_clob_staging(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_docs NUMBER := 0;
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_json_clob_stg';
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m3_summary';

        pkg_finops_telemetry.start_probe('M3', 'BASELINE_CLOB_STAGING', 'ZIPFIAN', p_cache, p_rep);

        -- Step 1: Duplicate raw JSON into persistent RDBMS block storage (CLOB)
        INSERT INTO finops_json_clob_stg (doc_id, json_doc)
        SELECT ROWNUM, TO_CLOB(json_line)
          FROM finops_ext_json_lake;
        v_docs := SQL%ROWCOUNT;
        COMMIT;

        -- Step 2: Parse from staging table
        INSERT INTO finops_m3_summary (region_code, os_family, order_lines, gross_sales)
        SELECT m.region_code,
               jt.os_name,
               COUNT(*),
               SUM(jt.qty * jt.unit_price)
          FROM finops_json_clob_stg s,
               JSON_TABLE(s.json_doc, '$'
                   COLUMNS (
                       acct_id NUMBER       PATH '$.acct_id',
                       os_name VARCHAR2(16) PATH '$.device.os',
                       NESTED PATH '$.items[*]'
                       COLUMNS (
                           qty        NUMBER       PATH '$.qty',
                           unit_price NUMBER(12,2) PATH '$.unit_price'
                       )
                   )
               ) jt
          JOIN finops_master_accounts m ON jt.acct_id = m.acct_id
         GROUP BY m.region_code, jt.os_name;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_docs, 0, 'Duplicated CLOB staging + parse');
    END run_m3_baseline_clob_staging;

    PROCEDURE run_m3_plsql_ext_jsontable(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_docs     NUMBER := 0;
        v_audit_jo JSON_OBJECT_T := JSON_OBJECT_T();
    BEGIN
        SELECT COUNT(*) INTO v_docs FROM finops_ext_json_lake;
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m3_summary';

        pkg_finops_telemetry.start_probe('M3', 'PLSQL_EXT_JSON_TABLE', 'ZIPFIAN', p_cache, p_rep);

        INSERT INTO finops_m3_summary (region_code, os_family, order_lines, gross_sales)
        SELECT m.region_code,
               jt.os_name,
               COUNT(*),
               SUM(jt.qty * jt.unit_price)
          FROM finops_ext_json_lake ext,
               JSON_TABLE(ext.json_line, '$'
                   COLUMNS (
                       acct_id NUMBER       PATH '$.acct_id',
                       os_name VARCHAR2(16) PATH '$.device.os',
                       NESTED PATH '$.items[*]'
                       COLUMNS (
                           qty        NUMBER       PATH '$.qty',
                           unit_price NUMBER(12,2) PATH '$.unit_price'
                       )
                   )
               ) jt
          JOIN finops_master_accounts m ON jt.acct_id = m.acct_id
         GROUP BY m.region_code, jt.os_name;

        v_audit_jo.put('lake_docs_scanned', v_docs);
        v_audit_jo.put('zero_copy_gcs_mode', TRUE);
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_docs, 0, v_audit_jo.to_string());
    END run_m3_plsql_ext_jsontable;

END pkg_m3_json;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE BODY pkg_m4_gov AS

    PROCEDURE run_m4_baseline_abort_rerun(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_total   NUMBER;
        v_loaded  NUMBER := 0;
        v_aborted BOOLEAN := FALSE;
    BEGIN
        SELECT COUNT(*) INTO v_total FROM finops_dirty_src;
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_clean_m4';

        pkg_finops_telemetry.start_probe('M4', 'BASELINE_ABORT_RERUN', 'ZIPFIAN', p_cache, p_rep);

        -- Attempt 1: Monolithic batch insert hits dirty rows near end -> full ACID Rollback
        BEGIN
            INSERT INTO finops_fact_clean_m4 (rec_id, acct_id, amount, national_id, email, card_pan)
            SELECT rec_id, acct_id, amount, national_id, email, card_pan
              FROM finops_dirty_src
             ORDER BY rec_id;
            COMMIT;
        EXCEPTION
            WHEN OTHERS THEN
                ROLLBACK;
                v_aborted := TRUE;
        END;

        -- Attempt 2: Re-scan  entire dataset after failure
        IF v_aborted THEN
            INSERT INTO finops_fact_clean_m4 (rec_id, acct_id, amount, national_id, email, card_pan)
            SELECT rec_id, acct_id, amount, national_id, email, card_pan
              FROM finops_dirty_src
             WHERE amount > 0
               AND national_id IS NOT NULL;
            v_loaded := SQL%ROWCOUNT;
            COMMIT;
        END IF;

        pkg_finops_telemetry.stop_and_log(v_total, 0, 'Rollback + full rerun; clean_loaded=' || v_loaded);
    END run_m4_baseline_abort_rerun;

    PROCEDURE run_m4_plsql_errlog_redact(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_total      NUMBER;
        v_loaded     NUMBER := 0;
        v_quarantine NUMBER := 0;
        v_masked_chk NUMBER := 0;
    BEGIN
        SELECT COUNT(*) INTO v_total FROM finops_dirty_src;
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_fact_clean_m4';
        EXECUTE IMMEDIATE 'TRUNCATE TABLE err$_finops_fact_clean_m4';

        pkg_finops_telemetry.start_probe('M4', 'PLSQL_ERRLOG_REDACT', 'ZIPFIAN', p_cache, p_rep);

        -- Single-pass DML with row-level quarantine into ERR$ table (Zero Rollback)
        INSERT INTO finops_fact_clean_m4 (rec_id, acct_id, amount, national_id, email, card_pan)
        SELECT rec_id, acct_id, amount, national_id, email, card_pan
          FROM finops_dirty_src
           LOG ERRORS INTO err$_finops_fact_clean_m4 ('PILOT_M4_RUN') REJECT LIMIT UNLIMITED;
        v_loaded := SQL%ROWCOUNT;
        COMMIT;

        SELECT COUNT(*) INTO v_quarantine FROM err$_finops_fact_clean_m4;

        -- Evaluate runtime PII masking policy overhead across governed projection
        SELECT COUNT(*) INTO v_masked_chk
          FROM vw_finops_m4_redacted
         WHERE national_id_masked LIKE 'XXXXXXXXX%';

        pkg_finops_telemetry.stop_and_log(
            v_total,
            0,
            'Single-pass clean=' || v_loaded || ', quarantined=' || v_quarantine || ', redacted=' || v_masked_chk
        );
    END run_m4_plsql_errlog_redact;

END pkg_m4_gov;
/
SHOW ERRORS;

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

PROMPT === VERIFYING ZERO INVALID OBJECTS IN GCE SCHEMA ===
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID';
SELECT COUNT(*) AS invalid_count FROM user_objects WHERE status <> 'VALID';
EXIT;
