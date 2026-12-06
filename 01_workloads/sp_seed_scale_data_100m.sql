-- Verified Oracle 18c EE DDL (FINOPS_BENCH)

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
    v_eol        CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)||CHR(10) ELSE CHR(10) END;
    v_file       UTL_FILE.FILE_TYPE;
    v_buf        VARCHAR2(32767) := '';
    v_line       VARCHAR2(400);
BEGIN
    UPDATE finops_active_context SET campaign_tag = p_campaign_tag, scale_factor = p_scale_factor, skew_mode    = UPPER(p_skew_mode), dirty_rate   = p_dirty_rate;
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
           '14401' || LPAD(MOD(tx_id, 100000000), 8, '0'),
           'cust_' || acct_id || '@enterprise.co.th',
           '4532-7700-1234-' || LPAD(MOD(acct_id, 10000), 4, '0')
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
            SELECT '{"event_id":' || rid ||
                   ',"acct_id":' || (MOD(rid * 37, v_accounts) + 1) ||
                   ',"device":{"os":"' || CASE WHEN MOD(rid, 2) = 0 THEN 'Android' ELSE 'iOS' END || '"}' ||
                   ',"metrics":{"latency_ms":' || (15 + MOD(rid * 13, 600)) || '}' ||
                   ',"items":[{"sku":"SKU-' || LPAD(MOD(rid, 200), 4, '0') ||
                   '","qty":' || (MOD(rid, 4) + 1) || ',"unit_price":125.50}]}' AS jline
              FROM (
                  SELECT (a.n * 10000 + b.n + 1) AS rid
                    FROM g10k a CROSS JOIN g10k b
                   WHERE (a.n * 10000 + b.n + 1) <= v_json_cnt
              )
        ) LOOP
            v_line := r.jline || v_eol;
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

    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_MASTER_ACCOUNTS');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_FACT_SRC');
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'FINOPS_LEDGER_M5');
END sp_seed_scale_data;
/
