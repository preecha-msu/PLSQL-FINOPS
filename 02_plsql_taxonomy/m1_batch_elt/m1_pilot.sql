SET DEFINE OFF
-- =============================================================================
-- MODULE M1: High-Volume Batch & ELT (PGA Memory vs. Context-Switch CPU)
-- =============================================================================
CREATE OR REPLACE PACKAGE pkg_m1_elt AS
    TYPE t_src_cur IS REF CURSOR RETURN finops_fact_src%ROWTYPE;

    FUNCTION tf_stream_transform(p_cur IN t_src_cur)
        RETURN t_m1_fact_tab PIPELINED;

    PROCEDURE run_m1_baseline_rowloop(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m1_plsql_bulk_forall(p_limit IN NUMBER DEFAULT 5000, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m1_plsql_pipelined(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m1_elt;
/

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