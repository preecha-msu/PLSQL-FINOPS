#!/usr/bin/env bash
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
sudo podman run -d --name finops_ora_ee \
  --cpus=8 --memory=24g --shm-size=8g \
  --security-opt label=disable \
  -p 1521:1521 \
  -e ORACLE_SID=ORCLCDB \
  -e ORACLE_PDB=ORCLPDB1 \
  -e ORACLE_PWD="${FINOPS_PWD}" \
  -v /u01/oradata:/opt/oracle/oradata:Z \
  -v /opt/oracle/gcs_lake:/opt/oracle/gcs_lake:rshared \
  -v /opt/oracle/scripts:/opt/oracle/scripts:Z \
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
