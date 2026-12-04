SET DEFINE OFF
-- Run as SYSDBA inside FREEPDB1 (or target PDB):
-- sqlplus sys/FinOpsSys2026#@localhost:1521/FREEPDB1 as sysdba @01_workloads/00_grant_privs_sys.sql
ALTER SESSION SET CONTAINER = FREEPDB1;

DECLARE
    v_cnt NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM dba_users WHERE username = 'FINOPS_BENCH';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE USER finops_bench IDENTIFIED BY "FinOps2026#Bench" QUOTA UNLIMITED ON USERS';
    END IF;
END;
/

GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE JOB, ALTER SYSTEM TO finops_bench;
GRANT SELECT ON sys.v_$mystat TO finops_bench;
GRANT SELECT ON sys.v_$statname TO finops_bench;
GRANT EXECUTE ON sys.dbms_parallel_execute TO finops_bench;
GRANT EXECUTE ON sys.dbms_errlog TO finops_bench;
GRANT EXECUTE ON sys.utl_file TO finops_bench;

BEGIN
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON sys.dbms_redact TO finops_bench';
EXCEPTION
    WHEN OTHERS THEN NULL; -- Gracefully skipped on Free/XE editions
END;
/

CREATE OR REPLACE DIRECTORY finops_ext_dir AS '/opt/oracle/ext_data';
GRANT READ, WRITE ON DIRECTORY finops_ext_dir TO finops_bench;
EXIT;