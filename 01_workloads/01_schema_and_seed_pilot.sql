SET DEFINE OFF
-- =============================================================================
-- PLSQL-FINOPS Core Benchmark Tables & Deterministic In-DB Pilot Data Seeder
-- =============================================================================
DECLARE
    PROCEDURE drop_if_exists(p_sql IN VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql;
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
BEGIN
    drop_if_exists('DROP VIEW vw_finops_m4_redacted');
    drop_if_exists('DROP TABLE err$_finops_fact_clean_m4 PURGE');
    drop_if_exists('DROP TABLE finops_fact_clean_m4 PURGE');
    drop_if_exists('DROP TABLE finops_dirty_src PURGE');
    drop_if_exists('DROP TABLE finops_json_clob_stg PURGE');
    drop_if_exists('DROP TABLE finops_m3_summary PURGE');
    drop_if_exists('DROP TABLE finops_m2_summary PURGE');
    drop_if_exists('DROP TABLE finops_fact_target_m1 PURGE');
    drop_if_exists('DROP TABLE finops_ledger_m5 PURGE');
    drop_if_exists('DROP TABLE finops_fact_src PURGE');
    drop_if_exists('DROP TABLE finops_master_accounts PURGE');
    drop_if_exists('DROP TYPE t_m1_fact_tab');
    drop_if_exists('DROP TYPE t_m1_fact_obj');
END;
/

CREATE TABLE finops_master_accounts (
    acct_id       NUMBER PRIMARY KEY,
    region_code   VARCHAR2(16) NOT NULL,
    risk_tier     VARCHAR2(16) NOT NULL,
    credit_limit  NUMBER(14,2) NOT NULL,
    active_flag   CHAR(1)      DEFAULT 'Y'
);

CREATE TABLE finops_fact_src (
    tx_id         NUMBER PRIMARY KEY,
    acct_id       NUMBER       NOT NULL,
    tx_type       VARCHAR2(16) NOT NULL,
    amount        NUMBER(14,2) NOT NULL,
    fee_rate      NUMBER(6,4)  NOT NULL,
    channel       VARCHAR2(16) NOT NULL,
    anomaly_score NUMBER(6,4)  NOT NULL,
    tx_ts         TIMESTAMP    NOT NULL
);
CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id);

CREATE TABLE finops_fact_target_m1 (
    tx_id         NUMBER,
    acct_id       NUMBER,
    net_amount    NUMBER(14,2),
    risk_band     VARCHAR2(12),
    processed_ts  TIMESTAMP
);

CREATE TABLE finops_m2_summary (
    region_code    VARCHAR2(16),
    risk_tier      VARCHAR2(16),
    flagged_cnt    NUMBER,
    flagged_volume NUMBER(18,2)
);

CREATE TABLE finops_json_clob_stg (
    doc_id   NUMBER,
    json_doc CLOB CHECK (json_doc IS JSON)
);

CREATE TABLE finops_m3_summary (
    region_code  VARCHAR2(16),
    os_family    VARCHAR2(16),
    order_lines  NUMBER,
    gross_sales  NUMBER(18,2)
);

CREATE TABLE finops_dirty_src (
    rec_id      NUMBER,
    acct_id     NUMBER,
    amount      NUMBER(14,2),
    national_id VARCHAR2(20),
    email       VARCHAR2(80),
    card_pan    VARCHAR2(24)
);

CREATE TABLE finops_fact_clean_m4 (
    rec_id      NUMBER PRIMARY KEY,
    acct_id     NUMBER       NOT NULL,
    amount      NUMBER(14,2) CONSTRAINT chk_m4_pos_amt CHECK (amount > 0),
    national_id VARCHAR2(20) NOT NULL,
    email       VARCHAR2(80),
    card_pan    VARCHAR2(24)
);

BEGIN
    DBMS_ERRLOG.CREATE_ERROR_LOG(
        dml_table_name     => 'FINOPS_FACT_CLEAN_M4',
        err_log_table_name => 'ERR$_FINOPS_FACT_CLEAN_M4'
    );
END;
/

CREATE TABLE finops_ledger_m5 (
    acct_id          NUMBER PRIMARY KEY,
    region_code      VARCHAR2(16),
    tx_count         NUMBER,
    rolling_exposure NUMBER(18,2),
    util_ratio       NUMBER(10,4),
    updated_tag      VARCHAR2(24)
);

CREATE OR REPLACE TYPE t_m1_fact_obj AS OBJECT (
    tx_id        NUMBER,
    acct_id      NUMBER,
    net_amount   NUMBER(14,2),
    risk_band    VARCHAR2(12),
    processed_ts TIMESTAMP
);
/

CREATE OR REPLACE TYPE t_m1_fact_tab AS TABLE OF t_m1_fact_obj;
/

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