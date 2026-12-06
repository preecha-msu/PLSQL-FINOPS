SET DEFINE OFF
DECLARE
    v_cnt NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM dba_users WHERE username = 'FINOPS_BENCH';
    EXECUTE IMMEDIATE 'ALTER SESSION SET "_ORACLE_SCRIPT"=TRUE';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE USER finops_bench IDENTIFIED BY "FinOps2026#Bench" QUOTA UNLIMITED ON USERS';
    ELSE
        EXECUTE IMMEDIATE 'ALTER USER finops_bench IDENTIFIED BY "FinOps2026#Bench" QUOTA UNLIMITED ON USERS';
    END IF;
END;
/
GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE JOB, ALTER SYSTEM TO finops_bench;
GRANT SELECT ON sys.v_$mystat TO finops_bench;
GRANT SELECT ON sys.v_$statname TO finops_bench;
GRANT EXECUTE ON sys.dbms_parallel_execute TO finops_bench;
GRANT EXECUTE ON sys.dbms_errlog TO finops_bench;
GRANT EXECUTE ON sys.utl_file TO finops_bench;
CREATE OR REPLACE DIRECTORY finops_ext_dir AS 'E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\01_workloads\pilot_generated';
GRANT READ, WRITE ON DIRECTORY finops_ext_dir TO finops_bench;
EXIT;