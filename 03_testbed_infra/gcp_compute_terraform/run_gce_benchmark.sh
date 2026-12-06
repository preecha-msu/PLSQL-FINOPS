#!/usr/bin/env bash
# Zero-Estimation Google Cloud GCE (n2-standard-8 + GCS) Isolated Benchmark Runner
set -euo pipefail

GCS_BUCKET="${1:?Usage: ./run_gce_benchmark.sh <GCS_BUCKET_NAME> <ORACLE_DSN> <FINOPS_PWD>}"
ORA_DSN="${2:-localhost:1521/ORCLPDB1}"
FINOPS_PWD="${3:?Missing FINOPS_BENCH password}"
MOUNT_DIR="/opt/oracle/gcs_lake"
IFACE=$(ip route get 8.8.8.8 | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1); exit}')

echo "==> [1/4] Mounting GCS Bucket gs://${GCS_BUCKET} to ${MOUNT_DIR} via gcsfuse..."
mountpoint -q "${MOUNT_DIR}" || gcsfuse --implicit-dirs -o allow_other "${GCS_BUCKET}" "${MOUNT_DIR}"

echo "==> [2/4] Verifying 8-vCPU Parity (Rejecting 2-CPU Free Edition Cap)..."
CPU_CNT=$(sqlplus -S -L "finops_bench/${FINOPS_PWD}@${ORA_DSN}" <<'SQL'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT TRIM(value) FROM v$parameter WHERE name='cpu_count';
EXIT;
SQL
)
echo "    Detected Oracle cpu_count = ${CPU_CNT}"
if [ "${CPU_CNT}" -lt 8 ]; then
  echo "[ERROR] Oracle cpu_count (${CPU_CNT}) < 8! Unbiased parity requires 8-vCPU unlocked instance." >&2
  exit 1
fi

echo "==> [3/4] Running Isolated 7-Scale Cold-Parity Campaign (SGA + Linux /proc/sys/vm/drop_caches)..."
for S in 1 10 30 100 300 500 1000; do
  sqlplus -L "finops_bench/${FINOPS_PWD}@${ORA_DSN}" <<SQL
SET DEFINE OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE
DELETE FROM plsql_finops_multiscale_v3 WHERE campaign_tag='GCP_LIVE_7TIER' AND scale_factor=${S};
COMMIT;
EXEC sp_seed_scale_data(${S}, 1000, 'ZIPFIAN', 0.05, 'GCP_LIVE_7TIER', 'N');
EXIT;
SQL
  for REP in $(seq 1 10); do
    for CALL in       "pkg_m1_elt.run_m1_baseline_rowloop('COLD', ${REP});"       "pkg_m1_elt.run_m1_plsql_bulk_forall(5000, 'COLD', ${REP});"       "pkg_m1_elt.run_m1_plsql_pipelined('COLD', ${REP});"       "pkg_m2_gravity.run_m2_baseline_sim_egress('COLD', ${REP});"       "pkg_m2_gravity.run_m2_plsql_indb_gravity('COLD', ${REP});"       "pkg_m3_json.run_m3_baseline_clob_staging('COLD', ${REP});"       "pkg_m3_json.run_m3_plsql_ext_jsontable('COLD', ${REP});"       "pkg_m4_gov.run_m4_baseline_abort_rerun('COLD', ${REP});"       "pkg_m4_gov.run_m4_plsql_errlog_redact('COLD', ${REP});"       "pkg_m5_parallel.run_m5_baseline_serial('COLD', ${REP});"       "pkg_m5_parallel.run_m5_plsql_parallel_chunks(4, 'COLD', ${REP});"
    do
      sudo sh -c "sync && echo 3 > /proc/sys/vm/drop_caches"
      TX_BEFORE=$(cat "/sys/class/net/${IFACE}/statistics/tx_bytes")
      sqlplus -L "finops_bench/${FINOPS_PWD}@${ORA_DSN}" <<SQL
SET DEFINE OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE
EXEC ${CALL}
EXIT;
SQL
      TX_AFTER=$(cat "/sys/class/net/${IFACE}/statistics/tx_bytes")
      echo "[GCP S=${S} Rep=${REP}] ${CALL} | NIC_TX_DELTA=$((TX_AFTER - TX_BEFORE)) bytes"
    done
  done
done
echo "==> [4/4] Campaign Complete. Ready for CSV extraction & SHA-256 verification."
