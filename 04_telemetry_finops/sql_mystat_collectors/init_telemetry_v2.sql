SET DEFINE OFF
SET SCAN OFF
SET VERIFY OFF
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE plsql_finops_telemetry_v2 PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE plsql_finops_telemetry_v2 (
    run_id              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_tag        VARCHAR2(32)  NOT NULL,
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

CREATE OR REPLACE PACKAGE pkg_finops_telemetry_v2 AS
    PROCEDURE start_probe(p_flush_cache IN BOOLEAN DEFAULT FALSE);
    PROCEDURE end_probe(
        p_campaign_tag   IN VARCHAR2,
        p_module_code    IN VARCHAR2,
        p_variant_name   IN VARCHAR2,
        p_cache_mode     IN VARCHAR2,
        p_rep_no         IN NUMBER,
        p_rows_processed IN NUMBER,
        p_egress_bytes   IN NUMBER DEFAULT 0,
        p_task_prefix    IN VARCHAR2 DEFAULT NULL
    );
END pkg_finops_telemetry_v2;
/

CREATE OR REPLACE PACKAGE BODY pkg_finops_telemetry_v2 AS
    g_ts_start      TIMESTAMP;
    g_cpu_start     NUMBER;
    g_pga_start     NUMBER;
    g_gets_start    NUMBER;
    g_preads_start  NUMBER;
    g_redo_start    NUMBER;

    FUNCTION get_mystat(p_name IN VARCHAR2) RETURN NUMBER IS
        v_val NUMBER := 0;
    BEGIN
        SELECT ms.value INTO v_val
          FROM sys.v_$mystat ms
          JOIN sys.v_$statname sn ON ms.statistic# = sn.statistic#
         WHERE sn.name = p_name;
        RETURN NVL(v_val, 0);
    END get_mystat;

    FUNCTION interval_to_sec(p_iv IN INTERVAL DAY TO SECOND) RETURN NUMBER IS
    BEGIN
        IF p_iv IS NULL THEN RETURN 0; END IF;
        RETURN EXTRACT(DAY FROM p_iv) * 86400
             + EXTRACT(HOUR FROM p_iv) * 3600
             + EXTRACT(MINUTE FROM p_iv) * 60
             + EXTRACT(SECOND FROM p_iv);
    END interval_to_sec;

    PROCEDURE start_probe(p_flush_cache IN BOOLEAN DEFAULT FALSE) IS
    BEGIN
        DBMS_SESSION.FREE_UNUSED_USER_MEMORY;
        IF p_flush_cache THEN
            EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH BUFFER_CACHE';
        END IF;
        g_pga_start    := get_mystat('session pga memory');
        g_cpu_start    := get_mystat('CPU used by this session');
        g_gets_start   := get_mystat('consistent gets') + get_mystat('db block gets');
        g_preads_start := get_mystat('physical reads');
        g_redo_start   := get_mystat('redo size');
        g_ts_start     := SYSTIMESTAMP;
    END start_probe;

    PROCEDURE end_probe(
        p_campaign_tag   IN VARCHAR2,
        p_module_code    IN VARCHAR2,
        p_variant_name   IN VARCHAR2,
        p_cache_mode     IN VARCHAR2,
        p_rep_no         IN NUMBER,
        p_rows_processed IN NUMBER,
        p_egress_bytes   IN NUMBER DEFAULT 0,
        p_task_prefix    IN VARCHAR2 DEFAULT NULL
    ) IS
        v_ts_end       TIMESTAMP := SYSTIMESTAMP;
        v_elap_sec     NUMBER;
        v_cpu_coord    NUMBER;
        v_cpu_workers  NUMBER := 0;
        v_pga_peak     NUMBER;
        v_gets_delta   NUMBER;
        v_preads_delta NUMBER;
        v_redo_mb      NUMBER;
    BEGIN
        IF p_rows_processed IS NULL OR p_rows_processed <= 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Invalid rows_processed: must be > 0');
        END IF;

        v_elap_sec     := GREATEST(interval_to_sec(v_ts_end - g_ts_start), 0.000001);
        v_cpu_coord    := GREATEST((get_mystat('CPU used by this session') - g_cpu_start) / 100.0, 0);
        v_pga_peak     := get_mystat('session pga memory max') / (1024.0 * 1024.0);
        v_gets_delta   := GREATEST((get_mystat('consistent gets') + get_mystat('db block gets')) - g_gets_start, 0);
        v_preads_delta := GREATEST(get_mystat('physical reads') - g_preads_start, 0);
        v_redo_mb      := GREATEST(get_mystat('redo size') - g_redo_start, 0) / (1024.0 * 1024.0);

        IF p_task_prefix IS NOT NULL THEN
            SELECT NVL(SUM(
                       EXTRACT(DAY FROM cpu_used) * 86400 +
                       EXTRACT(HOUR FROM cpu_used) * 3600 +
                       EXTRACT(MINUTE FROM cpu_used) * 60 +
                       EXTRACT(SECOND FROM cpu_used)
                   ), 0)
              INTO v_cpu_workers
              FROM user_scheduler_job_run_details
             WHERE UPPER(job_name) LIKE UPPER(p_task_prefix) || '%'
               AND log_date >= g_ts_start - INTERVAL '2' SECOND;
        END IF;

        INSERT INTO plsql_finops_telemetry_v2 (
            campaign_tag, module_code, variant_name, cache_mode, rep_no,
            rows_processed, elapsed_sec, cpu_coord_sec, cpu_workers_sec, cpu_total_sec,
            pga_start_mb, pga_peak_mb, pga_delta_mb,
            logical_gets, physical_reads, redo_mb, egress_mb
        ) VALUES (
            p_campaign_tag, p_module_code, p_variant_name, p_cache_mode, p_rep_no,
            p_rows_processed, v_elap_sec, v_cpu_coord, v_cpu_workers, (v_cpu_coord + v_cpu_workers),
            (g_pga_start / (1024.0 * 1024.0)),
            v_pga_peak,
            GREATEST(v_pga_peak - (g_pga_start / (1024.0 * 1024.0)), 0),
            v_gets_delta, v_preads_delta, v_redo_mb,
            GREATEST(NVL(p_egress_bytes, 0), 0) / (1024.0 * 1024.0)
        );
        COMMIT;
    END end_probe;
END pkg_finops_telemetry_v2;
/
SHOW ERRORS;

PROMPT === INSTALLED PACKAGES & PROCEDURES IN FINOPS_BENCH ===
COLUMN object_name FORMAT A28
COLUMN procedure_name FORMAT A30
SELECT object_name, procedure_name
  FROM user_procedures
 WHERE procedure_name IS NOT NULL
 ORDER BY object_name, subprogram_id;
EXIT;