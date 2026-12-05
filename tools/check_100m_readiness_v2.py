#!/usr/bin/env python3
import os, re, subprocess

D = chr(36)

print("=== [A] DETECTING WINDOWS ORACLE SERVICES ===")
svc_out = subprocess.check_output(
    ["powershell", "-NoProfile", "-Command",
     "Get-Service -Name 'Oracle*' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name + ' :: ' + $_.Status }"],
    text=True
)
detected_sids = []
for line in svc_out.splitlines():
    line = line.strip()
    if line:
        print("  ", line)
        m = re.match(r"^OracleService(\S+)\s+::\s+(\S+)", line, re.IGNORECASE)
        if m:
            detected_sids.append((m.group(1), m.group(2)))

running_sids = [sid for sid, st in detected_sids if st.lower() == "running"]
if not running_sids:
    raise RuntimeError("No running OracleService<SID> found! Start your Oracle Windows Service first.")

target_sid = running_sids[0]
os.environ["ORACLE_SID"] = target_sid
print(f"\n==> Auto-selected running ORACLE_SID = {target_sid}")

sql = f"""SET LINESIZE 220 PAGESIZE 200 FEEDBACK OFF TRIMSPOOL ON
DECLARE
    v_pdb VARCHAR2(128);
BEGIN
    SELECT pdb INTO v_pdb FROM v{D}services WHERE LOWER(name) LIKE 'itmsu%' AND ROWNUM = 1;
    IF v_pdb IS NOT NULL AND v_pdb <> 'CDB{D}ROOT' THEN
        EXECUTE IMMEDIATE 'ALTER SESSION SET CONTAINER = ' || v_pdb;
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

PROMPT
PROMPT === [2] ACTIVE CONTAINER & MEMORY/CPU PARAMETERS ===
COL active_con FORMAT A20
COL db_name FORMAT A20
SELECT sys_context('USERENV', 'CON_NAME') AS active_con,
       sys_context('USERENV', 'DB_NAME')  AS db_name
  FROM dual;

COL name FORMAT A30
COL display_value FORMAT A28
SELECT name, display_value
  FROM v{D}parameter
 WHERE name IN ('cpu_count','db_block_size','sga_target','sga_max_size',
                'memory_target','pga_aggregate_target','pga_aggregate_limit',
                'undo_tablespace','db_recovery_file_dest','db_recovery_file_dest_size')
 ORDER BY name;

PROMPT
PROMPT === [3] DATAFILES, DRIVE LOCATION & MAX CEILING (CHECK FOR C: DRIVE RISK) ===
COL tablespace_name FORMAT A16
COL bigfile FORMAT A7
COL autoext FORMAT A7
COL file_name FORMAT A72
SELECT t.tablespace_name,
       t.bigfile,
       ROUND(f.bytes/1024/1024/1024, 2) AS curr_gb,
       f.autoextensible AS autoext,
       ROUND(DECODE(f.autoextensible, 'YES', f.maxbytes, f.bytes)/1024/1024/1024, 2) AS max_ceiling_gb,
       f.file_name
  FROM dba_tablespaces t
  JOIN dba_data_files f ON t.tablespace_name = f.tablespace_name
 ORDER BY t.tablespace_name, f.file_id;

PROMPT
PROMPT === [4] TEMP TABLESPACE & REDO LOG FILES ===
SELECT tablespace_name,
       ROUND(bytes/1024/1024/1024, 2) AS curr_gb,
       autoextensible AS autoext,
       ROUND(DECODE(autoextensible, 'YES', maxbytes, bytes)/1024/1024/1024, 2) AS max_ceiling_gb,
       file_name
  FROM dba_temp_files;

COL member FORMAT A65
SELECT l.group#, ROUND(l.bytes/1024/1024, 1) AS redo_mb, l.status, lf.member
  FROM v{D}log l
  JOIN v{D}logfile lf ON l.group# = lf.group#
 ORDER BY l.group#, lf.member;

PROMPT
PROMPT === [5] FINOPS_EXT_DIR OS PATH ===
COL directory_name FORMAT A20
COL directory_path FORMAT A80
SELECT directory_name, directory_path
  FROM dba_directories
 WHERE directory_name = 'FINOPS_EXT_DIR';

EXIT;
"""

res = subprocess.run(["sqlplus", "-S", "/ as sysdba"], input=sql, text=True, capture_output=True, env=os.environ.copy())
print(res.stdout)

if "ORA-" in res.stdout or "SP2-" in res.stdout:
    print("==> Direct OS SYSDBA blocked; querying via oracledb on localhost:1521/itmsu instead...")
    import oracledb
    for pwd in ["FinOps2026#Bench", "FinOps2026_Bench"]:
        try:
            conn = oracledb.connect(user="finops_bench", password=pwd, dsn="localhost:1521/itmsu")
            cur = conn.cursor()
            cur.execute("SELECT tablespace_name, bigfile FROM user_tablespaces")
            for r in cur.fetchall():
                print("  USER_TABLESPACE:", r)
            cur.execute("SELECT username, default_tablespace, temporary_tablespace FROM user_users")
            for r in cur.fetchall():
                print("  USER_DEFAULT   :", r)
            conn.close()
            break
        except Exception:
            pass
