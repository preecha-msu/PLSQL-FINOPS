SET DEFINE OFF
-- =============================================================================
-- PLSQL-FINOPS Master Pilot Test Runner (SQL*Plus / SQLcl)
-- Usage: sqlplus finops_bench/"FinOps2026#Bench"@localhost:1521/FREEPDB1 @run_all_pilot.sql
-- =============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220 PAGESIZE 100 TIMING ON

PROMPT ==> [1/4] Installing Kernel Telemetry & Benchmark Schema...
@04_telemetry_finops/sql_mystat_collectors/00_pkg_finops_telemetry.sql
@01_workloads/01_schema_and_seed_pilot.sql

PROMPT ==> [2/4] Compiling PL/SQL Taxonomy Modules M1 to M5...
@02_plsql_taxonomy/m1_batch_elt/m1_pilot.sql
@02_plsql_taxonomy/m2_data_gravity/m2_pilot.sql
@02_plsql_taxonomy/m3_hybrid_json_gcs/m3_pilot.sql
@02_plsql_taxonomy/m4_governance_errlog/m4_pilot.sql
@02_plsql_taxonomy/m5_parallel_execute/m5_pilot.sql

PROMPT ==> [3/4] Seeding Deterministic Pilot Dataset (200,000 Fact Rows, Zipfian Skew, 5% Dirty)...
EXEC sp_seed_pilot_data(p_rows => 200000, p_skew_mode => 'ZIPFIAN', p_dirty_rate => 0.05);

PROMPT ==> [4/4] Executing 3-Repetition Cold & Warm Pilot Campaign Across M1..M5...
BEGIN
    pkg_finops_telemetry.set_env_label('PILOT_LOCAL_OR_GCE');
    FOR rep IN 1 .. 3 LOOP
        FOR cm IN (SELECT 'COLD' AS mode_name FROM dual UNION ALL SELECT 'WARM' FROM dual) LOOP
            pkg_m1_elt.run_m1_baseline_rowloop(cm.mode_name, rep);
            pkg_m1_elt.run_m1_plsql_bulk_forall(500,   cm.mode_name, rep);
            pkg_m1_elt.run_m1_plsql_bulk_forall(5000,  cm.mode_name, rep);
            pkg_m1_elt.run_m1_plsql_bulk_forall(25000, cm.mode_name, rep);
            pkg_m1_elt.run_m1_plsql_pipelined(cm.mode_name, rep);

            pkg_m2_gravity.run_m2_baseline_sim_egress(cm.mode_name, rep);
            pkg_m2_gravity.run_m2_plsql_indb_gravity(cm.mode_name, rep);

            pkg_m3_json.run_m3_baseline_clob_staging(cm.mode_name, rep);
            pkg_m3_json.run_m3_plsql_ext_jsontable(cm.mode_name, rep);

            pkg_m4_gov.run_m4_baseline_abort_rerun(cm.mode_name, rep);
            pkg_m4_gov.run_m4_plsql_errlog_redact(cm.mode_name, rep);

            pkg_m5_parallel.run_m5_baseline_serial(cm.mode_name, rep);
            pkg_m5_parallel.run_m5_plsql_parallel_chunks(4, cm.mode_name, rep);
        END LOOP;
    END LOOP;
END;
/

COLUMN module_code  FORMAT A6
COLUMN variant_name FORMAT A24
COLUMN cache_mode   FORMAT A6
SELECT module_code,
       variant_name,
       cache_mode,
       COUNT(*) AS runs,
       ROUND(MEDIAN(elapsed_sec), 4) AS med_elap_s,
       ROUND(MEDIAN(cpu_sec), 4)     AS med_cpu_s,
       ROUND(MEDIAN(pga_peak_mb), 2) AS med_pga_mb,
       ROUND(MEDIAN(redo_size_mb), 2) AS med_redo_mb,
       ROUND(MEDIAN(egress_bytes_est) / (1024*1024), 2) AS egress_mb
  FROM plsql_finops_telemetry_log
 GROUP BY module_code, variant_name, cache_mode
 ORDER BY module_code, cache_mode, med_elap_s DESC;

EXIT;