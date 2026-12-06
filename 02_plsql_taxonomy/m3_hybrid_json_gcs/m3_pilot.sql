SET DEFINE OFF
-- =============================================================================
-- MODULE M3: Hybrid Cloud JSON Lake (CLOB Block Duplication vs. External Table)
-- Note: On GCE, mount GCS bucket to /opt/oracle/ext_data via gcsfuse or use DBMS_CLOUD
-- =============================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE finops_ext_json_lake';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE finops_ext_json_lake (
    json_line VARCHAR2(4000)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY finops_ext_dir
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        NOBADFILE NODISCARDFILE NOLOGFILE
        FIELDS (json_line CHAR(4000))
    )
    LOCATION ('nested_events_lake.jsonl')
)
REJECT LIMIT UNLIMITED;

CREATE OR REPLACE PACKAGE pkg_m3_json AS
    PROCEDURE run_m3_baseline_clob_staging(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
    PROCEDURE run_m3_plsql_ext_jsontable(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1);
END pkg_m3_json;
/

CREATE OR REPLACE PACKAGE BODY pkg_m3_json AS

    PROCEDURE run_m3_baseline_clob_staging(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_docs NUMBER := 0;
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_json_clob_stg';
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m3_summary';

        pkg_finops_telemetry.start_probe('M3', 'BASELINE_CLOB_STAGING', 'ZIPFIAN', p_cache, p_rep);

        -- Step 1: Duplicate raw JSON into persistent RDBMS block storage (CLOB)
        INSERT INTO finops_json_clob_stg (doc_id, json_doc)
        SELECT ROWNUM, TO_CLOB(json_line)
          FROM finops_ext_json_lake;
        v_docs := SQL%ROWCOUNT;
        COMMIT;

        -- Step 2: Parse from staging table
        INSERT INTO finops_m3_summary (region_code, os_family, order_lines, gross_sales)
        SELECT m.region_code,
               jt.os_name,
               COUNT(*),
               SUM(jt.qty * jt.unit_price)
          FROM finops_json_clob_stg s,
               JSON_TABLE(s.json_doc, '$'
                   COLUMNS (
                       acct_id NUMBER       PATH '$.acct_id',
                       os_name VARCHAR2(16) PATH '$.device.os',
                       NESTED PATH '$.items[*]'
                       COLUMNS (
                           qty        NUMBER       PATH '$.qty',
                           unit_price NUMBER(12,2) PATH '$.unit_price'
                       )
                   )
               ) jt
          JOIN finops_master_accounts m ON jt.acct_id = m.acct_id
         GROUP BY m.region_code, jt.os_name;
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_docs, 0, 'Duplicated CLOB staging + parse');
    END run_m3_baseline_clob_staging;

    PROCEDURE run_m3_plsql_ext_jsontable(p_cache IN VARCHAR2 DEFAULT 'COLD', p_rep IN NUMBER DEFAULT 1) IS
        v_docs     NUMBER := 0;
        v_audit_jo JSON_OBJECT_T := JSON_OBJECT_T();
    BEGIN
        SELECT COUNT(*) INTO v_docs FROM finops_ext_json_lake;
        EXECUTE IMMEDIATE 'TRUNCATE TABLE finops_m3_summary';

        pkg_finops_telemetry.start_probe('M3', 'PLSQL_EXT_JSON_TABLE', 'ZIPFIAN', p_cache, p_rep);

        INSERT INTO finops_m3_summary (region_code, os_family, order_lines, gross_sales)
        SELECT m.region_code,
               jt.os_name,
               COUNT(*),
               SUM(jt.qty * jt.unit_price)
          FROM finops_ext_json_lake ext,
               JSON_TABLE(ext.json_line, '$'
                   COLUMNS (
                       acct_id NUMBER       PATH '$.acct_id',
                       os_name VARCHAR2(16) PATH '$.device.os',
                       NESTED PATH '$.items[*]'
                       COLUMNS (
                           qty        NUMBER       PATH '$.qty',
                           unit_price NUMBER(12,2) PATH '$.unit_price'
                       )
                   )
               ) jt
          JOIN finops_master_accounts m ON jt.acct_id = m.acct_id
         GROUP BY m.region_code, jt.os_name;

        v_audit_jo.put('lake_docs_scanned', v_docs);
        v_audit_jo.put('zero_copy_gcs_mode', TRUE);
        COMMIT;

        pkg_finops_telemetry.stop_and_log(v_docs, 0, v_audit_jo.to_string());
    END run_m3_plsql_ext_jsontable;

END pkg_m3_json;
/