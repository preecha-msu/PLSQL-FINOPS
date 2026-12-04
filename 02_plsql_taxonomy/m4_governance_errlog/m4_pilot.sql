SET DEFINE OFF
-- =============================================================================
-- MODULE M4: Data Quality & PII Governance (Rollback Redo vs. DBMS_ERRLOG + Mask)
-- =============================================================================
CREATE OR REPLACE VIEW vw_finops_m4_redacted AS
SELECT rec_id,
       acct_id,
       amount,
       'XXXXXXXXX' || SUBSTR(national_id, -4) AS national_id_masked,
       REGEXP_REPLACE(email, '(^.).*(@.*$)', '\1***\2') AS email_masked,
       'XXXX-XXXX-XXXX-' || SUBSTR(card_pan, -4) AS card_pan_masked
  FROM finops_fact_clean_m4;

CREATE OR REPLACE PACKAGE pkg_m4_gov AS
    PROCEDURE run_m4_baseline_abort_rerun(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m4_plsql_errlog_redact(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m4_gov;
/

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

        -- Attempt 2: Re-scan & cleanse entire dataset after failure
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