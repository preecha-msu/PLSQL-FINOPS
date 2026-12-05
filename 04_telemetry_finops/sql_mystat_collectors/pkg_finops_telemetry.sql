-- Verified Oracle 18c EE DDL (FINOPS_BENCH)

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
