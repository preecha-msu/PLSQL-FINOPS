SET DEFINE OFF
-- =============================================================================
-- PLSQL-FINOPS Kernel Telemetry Collector (V$MYSTAT + Autonomous Logging)
-- =============================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE plsql_finops_telemetry_log PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE plsql_finops_telemetry_log (
    run_id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    env_label         VARCHAR2(24)  DEFAULT 'ON_PREM_OR_GCE',
    module_code       VARCHAR2(12)  NOT NULL,
    variant_name      VARCHAR2(36)  NOT NULL,
    skew_mode         VARCHAR2(16)  DEFAULT 'ZIPFIAN',
    cache_mode        VARCHAR2(10)  NOT NULL,
    repetition_no     NUMBER        DEFAULT 1,
    rows_processed    NUMBER        DEFAULT 0,
    elapsed_sec       NUMBER(12,4)  NOT NULL,
    cpu_sec           NUMBER(12,4)  NOT NULL,
    pga_delta_mb      NUMBER(12,3)  NOT NULL,
    pga_peak_mb       NUMBER(12,3)  NOT NULL,
    logical_gets      NUMBER        NOT NULL,
    physical_reads    NUMBER        NOT NULL,
    redo_size_mb      NUMBER(12,3)  NOT NULL,
    egress_bytes_est  NUMBER        DEFAULT 0,
    notes             VARCHAR2(200),
    captured_at       TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE OR REPLACE PACKAGE pkg_finops_telemetry AS
    g_env_label VARCHAR2(24) := 'PILOT_TESTBED';

    PROCEDURE set_env_label(p_env IN VARCHAR2);
    PROCEDURE parity_gate_flush(p_cache_mode IN VARCHAR2);
    PROCEDURE start_probe(
        p_module   IN VARCHAR2,
        p_variant  IN VARCHAR2,
        p_skew     IN VARCHAR2 DEFAULT 'ZIPFIAN',
        p_cache    IN VARCHAR2 DEFAULT 'WARM',
        p_rep      IN NUMBER   DEFAULT 1
    );
    PROCEDURE stop_and_log(
        p_rows         IN NUMBER,
        p_extra_egress IN NUMBER   DEFAULT 0,
        p_notes        IN VARCHAR2 DEFAULT NULL
    );
END pkg_finops_telemetry;
/

CREATE OR REPLACE PACKAGE BODY pkg_finops_telemetry AS
    g_module      VARCHAR2(12);
    g_variant     VARCHAR2(36);
    g_skew        VARCHAR2(16);
    g_cache       VARCHAR2(10);
    g_rep         NUMBER;

    g_t0_elap     NUMBER;
    g_t0_cpu      NUMBER;
    g_s0_pga      NUMBER;
    g_s0_gets     NUMBER;
    g_s0_preads   NUMBER;
    g_s0_redo     NUMBER;
    g_s0_sqlnet   NUMBER;

    FUNCTION get_mystat(p_stat_name IN VARCHAR2) RETURN NUMBER IS
        v_val NUMBER := 0;
    BEGIN
        SELECT m.value INTO v_val
          FROM sys.v_$mystat m
          JOIN sys.v_$statname n ON m.statistic# = n.statistic#
         WHERE n.name = p_stat_name;
        RETURN NVL(v_val, 0);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN 0;
    END get_mystat;

    PROCEDURE set_env_label(p_env IN VARCHAR2) IS
    BEGIN
        g_env_label := SUBSTR(p_env, 1, 24);
    END set_env_label;

    PROCEDURE parity_gate_flush(p_cache_mode IN VARCHAR2) IS
    BEGIN
        DBMS_SESSION.FREE_UNUSED_USER_MEMORY;
        IF UPPER(p_cache_mode) = 'COLD' THEN
            BEGIN
                EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH BUFFER_CACHE';
                EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH SHARED_POOL';
            EXCEPTION
                WHEN OTHERS THEN NULL;
            END;
        END IF;
    END parity_gate_flush;

    PROCEDURE start_probe(
        p_module   IN VARCHAR2,
        p_variant  IN VARCHAR2,
        p_skew     IN VARCHAR2 DEFAULT 'ZIPFIAN',
        p_cache    IN VARCHAR2 DEFAULT 'WARM',
        p_rep      IN NUMBER   DEFAULT 1
    ) IS
    BEGIN
        parity_gate_flush(p_cache);
        g_module    := p_module;
        g_variant   := p_variant;
        g_skew      := p_skew;
        g_cache     := UPPER(p_cache);
        g_rep       := p_rep;

        g_s0_pga    := get_mystat('session pga memory');
        g_s0_gets   := get_mystat('session logical reads');
        g_s0_preads := get_mystat('physical reads');
        g_s0_redo   := get_mystat('redo size');
        g_s0_sqlnet := get_mystat('bytes sent via SQL*Net to client');
        g_t0_elap   := DBMS_UTILITY.GET_TIME;
        g_t0_cpu    := DBMS_UTILITY.GET_CPU_TIME;
    END start_probe;

    PROCEDURE stop_and_log(
        p_rows         IN NUMBER,
        p_extra_egress IN NUMBER   DEFAULT 0,
        p_notes        IN VARCHAR2 DEFAULT NULL
    ) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_elap_sec  NUMBER(12,4);
        v_cpu_sec   NUMBER(12,4);
        v_pga_delta NUMBER(12,3);
        v_pga_peak  NUMBER(12,3);
        v_gets      NUMBER;
        v_preads    NUMBER;
        v_redo_mb   NUMBER(12,3);
        v_egress    NUMBER;
    BEGIN
        v_elap_sec  := GREATEST((DBMS_UTILITY.GET_TIME - g_t0_elap) / 100.0, 0.0001);
        v_cpu_sec   := GREATEST((DBMS_UTILITY.GET_CPU_TIME - g_t0_cpu) / 100.0, 0.0000);
        v_pga_delta := GREATEST((get_mystat('session pga memory') - g_s0_pga) / (1024 * 1024), 0);
        v_pga_peak  := get_mystat('session pga memory max') / (1024 * 1024);
        v_gets      := GREATEST(get_mystat('session logical reads') - g_s0_gets, 0);
        v_preads    := GREATEST(get_mystat('physical reads') - g_s0_preads, 0);
        v_redo_mb   := GREATEST((get_mystat('redo size') - g_s0_redo) / (1024 * 1024), 0);
        v_egress    := GREATEST(get_mystat('bytes sent via SQL*Net to client') - g_s0_sqlnet, 0) + NVL(p_extra_egress, 0);

        INSERT INTO plsql_finops_telemetry_log (
            env_label, module_code, variant_name, skew_mode, cache_mode, repetition_no,
            rows_processed, elapsed_sec, cpu_sec, pga_delta_mb, pga_peak_mb,
            logical_gets, physical_reads, redo_size_mb, egress_bytes_est, notes
        ) VALUES (
            g_env_label, g_module, g_variant, g_skew, g_cache, g_rep,
            p_rows, v_elap_sec, v_cpu_sec, v_pga_delta, v_pga_peak,
            v_gets, v_preads, v_redo_mb, v_egress, p_notes
        );
        COMMIT;
    END stop_and_log;
END pkg_finops_telemetry;
/