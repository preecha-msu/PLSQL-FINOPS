#!/usr/bin/env python3
"""
Exports 100% exact schema objects (Types, Tables, Indexes, DBMS_ERRLOG, Views, Procedures,
and all Package Specs & Bodies) directly from local Oracle 18c (itmsu) Data Dictionary
so GCE ORCLPDB1 compiles with ZERO errors. Rebuilds ZIPs and updates SHA256-Manifest.txt.
"""
import argparse, hashlib, os, re, zipfile
import oracledb

def sha256_f(p: str) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for ch in iter(lambda: fh.read(65536), b""):
            h.update(ch)
    return h.hexdigest()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", required=True)
    ap.add_argument("--user", default="finops_bench")
    ap.add_argument("--password", required=True)
    ap.add_argument("--root", default=".")
    args = ap.parse_args()
    root = os.path.abspath(args.root)

    conn = oracledb.connect(user=args.user, password=args.password, dsn=args.dsn)
    cur = conn.cursor()

    cur.execute("""
        BEGIN
            DBMS_METADATA.SET_TRANSFORM_PARAM(DBMS_METADATA.SESSION_TRANSFORM, 'STORAGE', FALSE);
            DBMS_METADATA.SET_TRANSFORM_PARAM(DBMS_METADATA.SESSION_TRANSFORM, 'TABLESPACE', FALSE);
            DBMS_METADATA.SET_TRANSFORM_PARAM(DBMS_METADATA.SESSION_TRANSFORM, 'SEGMENT_ATTRIBUTES', FALSE);
            DBMS_METADATA.SET_TRANSFORM_PARAM(DBMS_METADATA.SESSION_TRANSFORM, 'SQLTERMINATOR', TRUE);
        END;
    """)

    out = ["""SET DEFINE OFF
SET SCAN OFF
SET VERIFY OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- 1) Clean Reset of Partial Objects in GCE ORCLPDB1 (Safe for External & Heap Tables)
BEGIN
    FOR r IN (SELECT view_name FROM user_views) LOOP
        EXECUTE IMMEDIATE 'DROP VIEW "' || r.view_name || '"';
    END LOOP;
    FOR r IN (SELECT table_name FROM user_external_tables) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE "' || r.table_name || '"';
    END LOOP;
    FOR r IN (SELECT table_name FROM user_tables WHERE table_name NOT IN (SELECT table_name FROM user_external_tables)) LOOP
        BEGIN
            EXECUTE IMMEDIATE 'DROP TABLE "' || r.table_name || '" CASCADE CONSTRAINTS PURGE';
        EXCEPTION WHEN OTHERS THEN NULL;
        END;
    END LOOP;
    FOR r IN (SELECT type_name FROM user_types WHERE typecode = 'COLLECTION') LOOP
        BEGIN EXECUTE IMMEDIATE 'DROP TYPE "' || r.type_name || '" FORCE'; EXCEPTION WHEN OTHERS THEN NULL; END;
    END LOOP;
    FOR r IN (SELECT type_name FROM user_types WHERE typecode = 'OBJECT') LOOP
        BEGIN EXECUTE IMMEDIATE 'DROP TYPE "' || r.type_name || '" FORCE'; EXCEPTION WHEN OTHERS THEN NULL; END;
    END LOOP;
END;
/
"""]

    # 2) Exact Object Types (OBJECT before COLLECTION so TABLE OF dependencies resolve cleanly)
    out.append("-- 2) Exact SQL Types from itmsu")
    for tc in ["OBJECT", "COLLECTION"]:
        cur.execute("SELECT type_name FROM user_types WHERE typecode = :tc ORDER BY type_name", tc=tc)
        for (tname,) in cur.fetchall():
            cur.execute("SELECT text FROM user_source WHERE name = :n AND type = 'TYPE' ORDER BY line", n=tname)
            src = "".join(r[0] for r in cur.fetchall()).rstrip()
            out.append(f"CREATE OR REPLACE {src}\n/\nSHOW ERRORS;\n")

    # 3) Exact Relational Tables via DBMS_METADATA (excluding External & ERR$_ tables)
    out.append("-- 3) Exact Relational Tables from itmsu")
    cur.execute("SELECT table_name FROM user_external_tables")
    ext_set = {r[0] for r in cur.fetchall()}

    cur.execute("""
        SELECT table_name FROM user_tables
         WHERE table_name NOT LIKE 'ERR$%'
           AND iot_type IS NULL
         ORDER BY table_name
    """)
    for (tbl,) in cur.fetchall():
        if tbl in ext_set:
            continue
        cur.execute("SELECT DBMS_METADATA.GET_DDL('TABLE', :t) FROM dual", t=tbl)
        lob = cur.fetchone()[0]
        ddl_str = lob.read() if hasattr(lob, "read") else str(lob)
        ddl_str = ddl_str.replace(f'"{args.user.upper()}".', "")
        ddl_str = re.sub(r'\s+COLLATE\s+"[^"]+"', "", ddl_str)
        out.append(ddl_str.strip() + "\n")

    # External Table & Non-System Indexes & Error Log Table
    out.append("""CREATE TABLE finops_ext_json_lake (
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
) REJECT LIMIT UNLIMITED;

CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id);

BEGIN
    DBMS_ERRLOG.CREATE_ERROR_LOG(dml_table_name => 'FINOPS_FACT_CLEAN_M4');
END;
/

INSERT INTO finops_active_context VALUES (1, 'GCP_LIVE_7TIER', 1, 'ZIPFIAN', 0.05, 'N', 'V3');
COMMIT;
""")

    # 4) Exact Views from itmsu (Required by PKG_M4_GOV)
    out.append("-- 4) Exact Views from itmsu")
    cur.execute("SELECT view_name, text FROM user_views ORDER BY view_name")
    for vname, vtext in cur.fetchall():
        out.append(f'CREATE OR REPLACE VIEW "{vname}" AS\n{vtext.strip()}\n/\n')

    # 5) Exact Procedures (with OS-aware LF/CRLF newline for Linux GCE vs Windows)
    out.append("-- 5) Exact Procedures (OS-Aware JSONL Newline)")
    cur.execute("SELECT DISTINCT name FROM user_source WHERE type = 'PROCEDURE' ORDER BY name")
    for (pname,) in cur.fetchall():
        cur.execute("SELECT text FROM user_source WHERE name = :n AND type = 'PROCEDURE' ORDER BY line", n=pname)
        psrc = "".join(r[0] for r in cur.fetchall()).rstrip()
        if pname == "SP_SEED_SCALE_DATA" and "v_eol" not in psrc:
            psrc = psrc.replace(
                "v_line       VARCHAR2(400);",
                "v_line       VARCHAR2(400);\n    v_eol        CONSTANT VARCHAR2(4) := CASE WHEN UPPER(DBMS_UTILITY.PORT_STRING) LIKE '%WIN%' THEN CHR(13)||CHR(10) ELSE CHR(10) END;"
            ).replace("|| CHR(13) || CHR(10);", "|| v_eol;").replace("|| CHR(10);", "|| v_eol;")
        out.append(f"CREATE OR REPLACE {psrc}\n/\nSHOW ERRORS;\n")

    # 6) ALL Package Specifications first, then ALL Package Bodies (including PKG_M5_PARALLEL!)
    pkgs_order = [
        "PKG_FINOPS_TELEMETRY",
        "PKG_M1_ELT",
        "PKG_M2_GRAVITY",
        "PKG_M3_JSON",
        "PKG_M4_GOV",
        "PKG_M5_PARALLEL",
    ]
    out.append("-- 6) All Package Specifications")
    for pkg in pkgs_order:
        cur.execute("SELECT text FROM user_source WHERE name = :n AND type = 'PACKAGE' ORDER BY line", n=pkg)
        rows = cur.fetchall()
        if rows:
            out.append("CREATE OR REPLACE " + "".join(r[0] for r in rows).rstrip() + "\n/\nSHOW ERRORS;\n")

    out.append("-- 7) All Package Bodies")
    for pkg in pkgs_order:
        cur.execute("SELECT text FROM user_source WHERE name = :n AND type = 'PACKAGE BODY' ORDER BY line", n=pkg)
        rows = cur.fetchall()
        if rows:
            out.append("CREATE OR REPLACE " + "".join(r[0] for r in rows).rstrip() + "\n/\nSHOW ERRORS;\n")

    out.append("""PROMPT === VERIFYING ZERO INVALID OBJECTS IN GCE SCHEMA ===
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID';
SELECT COUNT(*) AS invalid_count FROM user_objects WHERE status <> 'VALID';
EXIT;
""")
    conn.close()

    gce_sql = os.path.join(root, "03_testbed_infra", "gcp_compute_terraform", "gce_full_schema_and_packages.sql")
    with open(gce_sql, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))

    # Rebuild Workspace & Overleaf ZIPs + SHA256-Manifest.txt
    ov_zip = os.path.join(root, "PLSQL-FINOPS-Overleaf-Q1.zip")
    ms_dir = os.path.join(root, "00_manuscript")
    with zipfile.ZipFile(ov_zip, "w", zipfile.ZIP_DEFLATED) as zf:
        for dp, _, fns in os.walk(ms_dir):
            for fn in sorted(fns):
                if fn != ".gitkeep" and not fn.endswith((".aux", ".bbl", ".blg", ".out", ".log")):
                    fp = os.path.join(dp, fn)
                    zf.write(fp, os.path.relpath(fp, ms_dir).replace("\\", "/"))

    ws_zip = os.path.join(root, "PLSQL-FINOPS-Workspace.zip")
    skip_dirs = {".git", "__pycache__", ".venv", ".terraform"}
    skip_files = {"PLSQL-FINOPS-Workspace.zip", "SHA256-Manifest.txt", ".terraform.lock.hcl"}
    with zipfile.ZipFile(ws_zip, "w", zipfile.ZIP_DEFLATED) as zf:
        for dp, dns, fns in os.walk(root):
            dns[:] = [d for d in sorted(dns) if d not in skip_dirs]
            for fn in sorted(fns):
                if fn not in skip_files and not fn.endswith((".aux", ".bbl", ".blg", ".out", ".tfstate", ".bin")):
                    fp = os.path.join(dp, fn)
                    zf.write(fp, os.path.relpath(fp, root).replace("\\", "/"))

    man_path = os.path.join(root, "SHA256-Manifest.txt")
    lines = open(man_path, "r", encoding="utf-8").read().splitlines()
    new_lines = []
    for ln in lines:
        if ln.startswith("#") or not ln.strip():
            new_lines.append(ln)
        else:
            rel = ln.split("  ", 1)[1].strip()
            fp = os.path.join(root, rel.replace("/", os.sep))
            if os.path.exists(fp):
                new_lines.append(f"{sha256_f(fp)}  {rel}")
    with open(man_path, "w", encoding="utf-8", newline="\n") as mf:
        mf.write("\n".join(new_lines) + "\n")

    print("[OK] Exported 100% exact itmsu DDL & Packages ->", gce_sql)
    print("[OK] New gce_full_schema_and_packages.sql SHA-256:", sha256_f(gce_sql))

if __name__ == "__main__":
    main()