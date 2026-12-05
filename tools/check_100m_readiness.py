#!/usr/bin/env python3
import ctypes, os, shutil, subprocess

D = chr(36)

class MEMORYSTATUSEX(ctypes.Structure):
    _fields_ = [
        ("dwLength", ctypes.c_ulong),
        ("dwMemoryLoad", ctypes.c_ulong),
        ("ullTotalPhys", ctypes.c_ulonglong),
        ("ullAvailPhys", ctypes.c_ulonglong),
        ("ullTotalPageFile", ctypes.c_ulonglong),
        ("ullAvailPageFile", ctypes.c_ulonglong),
        ("ullTotalVirtual", ctypes.c_ulonglong),
        ("ullAvailVirtual", ctypes.c_ulonglong),
        ("sullAvailExtendedVirtual", ctypes.c_ulonglong),
    ]

mem = MEMORYSTATUSEX()
mem.dwLength = ctypes.sizeof(MEMORYSTATUSEX)
ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(mem))

print("=== [1] WINDOWS HOST RAM & DISK FREE SPACE ===")
print(f"Physical RAM  : Total = {mem.ullTotalPhys / (1024**3):.2f} GB  ::  Available = {mem.ullAvailPhys / (1024**3):.2f} GB")
for drv in ["C:/", "D:/", "E:/", "F:/"]:
    if os.path.exists(drv):
        u = shutil.disk_usage(drv)
        print(f"Drive {drv:<4s}    : Free  = {u.free / (1024**3):7.2f} GB  /  Total = {u.total / (1024**3):7.2f} GB")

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
SELECT sys_context('USERENV', 'CON_NAME') AS active_con,
       sys_context('USERENV', 'DB_NAME')  AS db_name
  FROM dual;

COL name FORMAT A28
COL display_value FORMAT A24
SELECT name, display_value
  FROM v{D}parameter
 WHERE name IN ('cpu_count','db_block_size','sga_target','sga_max_size',
                'memory_target','pga_aggregate_target','pga_aggregate_limit',
                'undo_tablespace','db_recovery_file_dest_size')
 ORDER BY name;

PROMPT
PROMPT === [3] DATAFILES, BIGFILE STATUS & MAX AUTOEXTEND CEILING ===
COL tablespace_name FORMAT A14
COL bigfile FORMAT A7
COL file_name FORMAT A68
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
PROMPT === [4] TEMP TABLESPACE & REDO LOG GROUPS ===
SELECT tablespace_name,
       ROUND(bytes/1024/1024/1024, 2) AS curr_gb,
       autoextensible AS autoext,
       ROUND(DECODE(autoextensible, 'YES', maxbytes, bytes)/1024/1024/1024, 2) AS max_ceiling_gb,
       file_name
  FROM dba_temp_files;

SELECT group#, thread#, ROUND(bytes/1024/1024, 1) AS redo_size_mb, members, status
  FROM v{D}log
 ORDER BY group#;

PROMPT
PROMPT === [5] FINOPS_EXT_DIR OS PATH ===
COL directory_name FORMAT A20
COL directory_path FORMAT A80
SELECT directory_name, directory_path
  FROM dba_directories
 WHERE directory_name = 'FINOPS_EXT_DIR';

EXIT;
"""

res = subprocess.run(["sqlplus", "-S", "/ as sysdba"], input=sql, text=True, capture_output=True)
print(res.stdout)
if res.stderr.strip():
    print("STDERR:", res.stderr)
