SET DEFINE OFF
-- =============================================================================
-- MODULE M2: In-Database Data Gravity (GCP Network Egress vs. DB Core Compute)
-- =============================================================================
CREATE OR REPLACE PACKAGE pkg_m2_gravity AS
    PROCEDURE run_m2_baseline_sim_egress(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m2_plsql_indb_gravity(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m2_gravity;
/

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

    -- Co-located In-DB PL/SQL filtering & regional aggregation (only ~1% summary leaves DB)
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