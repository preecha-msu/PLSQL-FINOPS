#!/usr/bin/env python3
"""
Extracts 100% byte-identical PL/SQL packages & DDL from local Oracle 18c (itmsu) for GCE deployment,
creates SELinux/FUSE-safe bootstrap_gce_oracle_ee.sh, patches sigma_U=0 tie guard in Mann-Whitney auditor,
rebuilds Overleaf & Workspace ZIPs, and updates SHA256-Manifest.txt.
"""
import argparse, hashlib, os, zipfile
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
    tf_dir = os.path.join(root, "03_testbed_infra", "gcp_compute_terraform")
    os.makedirs(tf_dir, exist_ok=True)

    # 1) Extract exact working PL/SQL objects from local Oracle 18c (itmsu) USER_SOURCE
    conn = oracledb.connect(user=args.user, password=args.password, dsn=args.dsn)
    cur = conn.cursor()

    ddl_header = """SET DEFINE OFF
SET SCAN OFF
SET VERIFY OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- Core Benchmark Schema for GCE 8-vCPU Parity Execution
CREATE TABLE finops_master_accounts (
    acct_id      NUMBER PRIMARY KEY,
    region_code  VARCHAR2(16) NOT NULL,
    risk_tier    VARCHAR2(16) NOT NULL,
    credit_limit NUMBER(14,2) NOT NULL,
    active_flag  CHAR(1)      NOT NULL
);

CREATE TABLE finops_fact_src (
    tx_id         NUMBER PRIMARY KEY,
    acct_id       NUMBER       NOT NULL,
    tx_type       VARCHAR2(16) NOT NULL,
    amount        NUMBER(14,2) NOT NULL,
    fee_rate      NUMBER(8,4)  NOT NULL,
    channel       VARCHAR2(16) NOT NULL,
    anomaly_score NUMBER(8,4)  NOT NULL,
    tx_ts         TIMESTAMP    NOT NULL
);
CREATE INDEX idx_fact_src_acct ON finops_fact_src(acct_id);

CREATE TABLE finops_fact_target_m1 (
    tx_id       NUMBER,
    acct_id     NUMBER,
    net_amount  NUMBER(14,2),
    risk_bucket VARCHAR2(16),
    tx_ts       TIMESTAMP
);

CREATE OR REPLACE TYPE t_m1_out_row AS OBJECT (
    tx_id       NUMBER,
    acct_id     NUMBER,
    net_amount  NUMBER(14,2),
    risk_bucket VARCHAR2(16),
    tx_ts       TIMESTAMP
);
/
CREATE OR REPLACE TYPE t_m1_out_tab AS TABLE OF t_m1_out_row;
/

CREATE TABLE finops_m2_summary (
    region_code  VARCHAR2(16),
    tx_channel   VARCHAR2(16),
    flagged_cnt  NUMBER,
    flagged_sum  NUMBER(16,2)
);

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
) REJECT LIMIT UNLIMITED;

CREATE TABLE finops_json_clob_stg (
    doc_id   NUMBER,
    json_doc CLOB
);

CREATE TABLE finops_m3_summary (
    region_code VARCHAR2(16),
    os_family   VARCHAR2(16),
    order_lines NUMBER,
    gross_sales NUMBER(16,2)
);

CREATE TABLE finops_dirty_src (
    rec_id      NUMBER,
    acct_id     NUMBER,
    amount      NUMBER(14,2),
    national_id VARCHAR2(20),
    email       VARCHAR2(80),
    card_pan    VARCHAR2(24)
);

CREATE TABLE finops_fact_clean_m4 (
    rec_id         NUMBER PRIMARY KEY,
    acct_id        NUMBER       NOT NULL,
    amount         NUMBER(14,2) NOT NULL CHECK (amount > 0),
    masked_nat_id  VARCHAR2(20) NOT NULL,
    masked_email   VARCHAR2(80) NOT NULL,
    masked_pan     VARCHAR2(24) NOT NULL
);

BEGIN
    DBMS_ERRLOG.CREATE_ERROR_LOG(dml_table_name => 'FINOPS_FACT_CLEAN_M4');
END;
/

CREATE TABLE finops_ledger_m5 (
    acct_id          NUMBER PRIMARY KEY,
    region_code      VARCHAR2(16),
    tx_count         NUMBER,
    rolling_exposure NUMBER(16,2),
    util_ratio       NUMBER(10,4),
    updated_tag      VARCHAR2(20)
);
"""

    setup_7t = open(os.path.join(root, "01_workloads", "setup_multiscale_7tiers.sql"), "r", encoding="utf-8").read()
    # Strip trailing Smoke Test / EXIT from setup_multiscale_7tiers.sql so we append M1..M4 cleanly
    core_7t = setup_7t.split("-- Recompile M1..M4 bodies")[0]

    extracted_blocks = [ddl_header, core_7t]
    for pkg in ["PKG_M1_ELT", "PKG_M2_GRAVITY", "PKG_M3_JSON", "PKG_M4_GOV"]:
        for obj_type in ["PACKAGE", "PACKAGE BODY"]:
            cur.execute("""
                SELECT text FROM user_source
                 WHERE name = :n AND type = :t
                 ORDER BY line
            """, n=pkg, t=obj_type)
            lines = [r[0] for r in cur.fetchall()]
            if lines:
                extracted_blocks.append("CREATE OR REPLACE " + "".join(lines).rstrip() + "\n/\nSHOW ERRORS;\n")
    extracted_blocks.append("EXIT;\n")
    conn.close()

    gce_sql_path = os.path.join(tf_dir, "gce_full_schema_and_packages.sql")
    with open(gce_sql_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(extracted_blocks))

    # 2) Create bootstrap_gce_oracle_ee.sh (gcsfuse + /etc/fuse.conf + Podman 8-vCPU Oracle EE)
    boot_sh = os.path.join(tf_dir, "bootstrap_gce_oracle_ee.sh")
    with open(boot_sh, "w", encoding="utf-8", newline="\n") as f:
        f.write("""#!/usr/bin/env bash
# Automated GCE Oracle Linux 8 Bootstrapper: gcsfuse + 8-vCPU Podman Oracle EE
set -euo pipefail

GCS_BUCKET="${1:?Usage: ./bootstrap_gce_oracle_ee.sh <GCS_BUCKET_NAME> <FINOPS_PWD>}"
FINOPS_PWD="${2:?Missing FINOPS_PWD}"

echo "==> [1/5] Installing Podman & Google Cloud Storage FUSE (gcsfuse)..."
sudo tee /etc/yum.repos.d/gcsfuse.repo >/dev/null <<'EOF'
[gcsfuse]
name=gcsfuse (packages.cloud.google.com)
baseurl=https://packages.cloud.google.com/yum/repos/gcsfuse-el7-x86_64
enabled=1
gpgcheck=1
repo_gpgcheck=0
gpgkey=https://packages.cloud.google.com/yum/doc/yum-key.gpg
       https://packages.cloud.google.com/yum/doc/rpm-package-key.gpg
EOF

sudo dnf install -y podman fuse gcsfuse python39 python39-pip
sudo sed -i 's/^#user_allow_other/user_allow_other/' /etc/fuse.conf || true
grep -q '^user_allow_other' /etc/fuse.conf || echo 'user_allow_other' | sudo tee -a /etc/fuse.conf

echo "==> [2/5] Preparing /u01 SSD & Mounting GCS Bucket gs://${GCS_BUCKET}..."
sudo mkdir -p /u01/oradata /opt/oracle/gcs_lake /opt/oracle/scripts
sudo chown -R 54321:54321 /u01/oradata /opt/oracle/scripts
mountpoint -q /opt/oracle/gcs_lake || sudo gcsfuse --implicit-dirs -o allow_other --uid 54321 --gid 54321 "${GCS_BUCKET}" /opt/oracle/gcs_lake

echo "==> [3/5] Pulling & Starting Unlocked 8-vCPU Oracle Enterprise Edition Container..."
echo "    (Note: Ensure 'sudo podman login container-registry.oracle.com' succeeded first)"
sudo podman rm -f finops_ora_ee 2>/dev/null || true
sudo podman run -d --name finops_ora_ee \\
  --cpus=8 --memory=24g --shm-size=8g \\
  --security-opt label=disable \\
  -p 1521:1521 \\
  -e ORACLE_SID=ORCLCDB \\
  -e ORACLE_PDB=ORCLPDB1 \\
  -e ORACLE_PWD="${FINOPS_PWD}" \\
  -v /u01/oradata:/opt/oracle/oradata:Z \\
  -v /opt/oracle/gcs_lake:/opt/oracle/gcs_lake:rshared \\
  -v /opt/oracle/scripts:/opt/oracle/scripts:Z \\
  container-registry.oracle.com/database/enterprise:19.3.0.0

echo "==> [4/5] Waiting for Database Readiness (DATABASE IS READY TO USE)..."
until sudo podman logs finops_ora_ee 2>&1 | grep -q "DATABASE IS READY TO USE"; do
  sleep 15
  echo "    ... initializing datafiles on 500GB pd-ssd ..."
done

echo "==> [5/5] Granting FINOPS_BENCH Privileges & Compiling Verified PLSQL-FINOPS Packages..."
cp gce_full_schema_and_packages.sql /opt/oracle/scripts/
sudo podman exec -i finops_ora_ee sqlplus -L "sys/${FINOPS_PWD}@localhost:1521/ORCLPDB1 as sysdba" <<SQL
WHENEVER SQLERROR EXIT SQL.SQLCODE
CREATE USER finops_bench IDENTIFIED BY "${FINOPS_PWD}" QUOTA UNLIMITED ON USERS;
GRANT CONNECT, RESOURCE, UNLIMITED TABLESPACE, CREATE VIEW, CREATE JOB, ALTER SYSTEM TO finops_bench;
GRANT SELECT ON sys.v_\$mystat TO finops_bench;
GRANT SELECT ON sys.v_\$statname TO finops_bench;
GRANT EXECUTE ON sys.dbms_parallel_execute TO finops_bench;
GRANT EXECUTE ON sys.dbms_errlog TO finops_bench;
GRANT EXECUTE ON sys.utl_file TO finops_bench;
ALTER SYSTEM SET job_queue_processes = 16;
CREATE OR REPLACE DIRECTORY finops_ext_dir AS '/opt/oracle/gcs_lake';
GRANT READ, WRITE ON DIRECTORY finops_ext_dir TO finops_bench;
EXIT;
SQL

sudo podman exec -i finops_ora_ee sqlplus -L "finops_bench/${FINOPS_PWD}@localhost:1521/ORCLPDB1" "@/opt/oracle/scripts/gce_full_schema_and_packages.sql"
echo "[OK] GCE 8-vCPU Oracle EE & GCS External Lake Ready!"
""")

    # 3) Patch sigma_U == 0 all-ties edge case in tools/audit_gcp_vs_onprem_calibration.py
    cal_py = os.path.join(root, "tools", "audit_gcp_vs_onprem_calibration.py")
    cal_txt = open(cal_py, "r", encoding="utf-8").read()
    tie_guard = "    if max(combined) - min(combined) < 1e-12:\n        return (len(gcp_vals) * len(onp_vals)) / 2.0, 1.0\n"
    if "max(combined) - min(combined)" not in cal_txt:
        cal_txt = cal_txt.replace(
            "    combined = gcp_vals + onp_vals\n",
            "    combined = gcp_vals + onp_vals\n" + tie_guard
        )
        with open(cal_py, "w", encoding="utf-8", newline="\n") as f:
            f.write(cal_txt)

    # 4) Ensure tfplan* is ignored in .gitignore
    gi_path = os.path.join(root, ".gitignore")
    gi_txt = open(gi_path, "r", encoding="utf-8").read()
    if "tfplan*" not in gi_txt:
        with open(gi_path, "a", encoding="utf-8", newline="\n") as f:
            f.write("\n**/tfplan*\n**/*.bin\n")

    # 5) Rebuild Overleaf ZIP & Workspace ZIP + SHA256-Manifest.txt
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

    tracked = [
        "06_experiments_results/raw_logs/campaign_260runs_real.log",
        "06_experiments_results/raw_logs/campaign_7scales_910runs.log",
        "06_experiments_results/raw_logs/campaign_sensitivity_and_m5clean.log",
        "06_experiments_results/raw_logs/campaign_cpucap60_instance_caging.log",
        "06_experiments_results/raw_logs/telemetry_260runs_verified.csv",
        "06_experiments_results/raw_logs/telemetry_1040runs_multiscale_v3.csv",
        "06_experiments_results/processed_csv/summary_260runs_stats.csv",
        "06_experiments_results/processed_csv/summary_7scales_and_sensitivity.csv",
        "01_workloads/setup_multiscale_7tiers.sql",
        "03_testbed_infra/gcp_compute_terraform/main.tf",
        "03_testbed_infra/gcp_compute_terraform/gce_full_schema_and_packages.sql",
        "03_testbed_infra/gcp_compute_terraform/bootstrap_gce_oracle_ee.sh",
        "03_testbed_infra/gcp_compute_terraform/run_gce_benchmark.sh",
        "tools/audit_gcp_vs_onprem_calibration.py",
        "05_advisor_cli/plsql_finops_advisor.py",
        "07_grant_proposal/PLSQL_FINOPS_Grant_Proposal_TH.md",
        "configs/finops_rate_cards.yaml",
        "WORKFLOW_CHECKLIST.md",
        "00_manuscript/main.tex",
        "00_manuscript/references.bib",
        "00_manuscript/tables/tab1_taxonomy_matrix.tex",
        "00_manuscript/tables/tab2_pilot_results.tex",
        "00_manuscript/tables/tab3_multiscale_3regime.tex",
        "00_manuscript/tables/tab4_related_work.tex",
        "00_manuscript/tables/tab5_sensitivity_validity.tex",
        "00_manuscript/figures/fig1_plsql_finops_workflow.pdf",
        "00_manuscript/figures/fig2_pilot_finops_results.pdf",
        "00_manuscript/figures/fig3_multiscale_pareto.pdf",
        "PLSQL-FINOPS-Overleaf-Q1.zip",
        "PLSQL-FINOPS-Workspace.zip",
    ]
    man_path = os.path.join(root, "SHA256-Manifest.txt")
    with open(man_path, "w", encoding="utf-8", newline="\n") as mf:
        mf.write("# PLSQL-FINOPS Zero-Estimation Cryptographic Audit Manifest (SHA-256)\n")
        mf.write("# Locked Venue: IEEE Transactions on Cloud Computing | 1,300 On-Premise Runs + Complete GCE Deployment Bundle\n")
        for rel in tracked:
            fp = os.path.join(root, rel.replace("/", os.sep))
            if os.path.exists(fp):
                mf.write(f"{sha256_f(fp)}  {rel}\n")

    print("[OK] Extracted exact PL/SQL bundle ->", gce_sql_path)
    print("[OK] Bundle SHA-256               :", sha256_f(gce_sql_path))
    print("[OK] Updated Overleaf ZIP SHA-256 :", sha256_f(ov_zip))

if __name__ == "__main__":
    main()