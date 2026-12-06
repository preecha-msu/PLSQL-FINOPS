-- Verified Oracle 18c EE DDL (FINOPS_BENCH)

CREATE OR REPLACE PACKAGE pkg_m5_parallel AS
    PROCEDURE recalc_chunk_range(p_start_id IN NUMBER, p_end_id IN NUMBER);
    PROCEDURE run_m5_baseline_serial(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m5_plsql_parallel_chunks(p_dop IN NUMBER DEFAULT 4, p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m5_parallel;
/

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
