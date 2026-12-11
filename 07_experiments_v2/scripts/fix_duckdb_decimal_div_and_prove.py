import ast, base64, hashlib, math, pathlib, tempfile
import duckdb, numpy as np, pandas as pd

runner = pathlib.Path(r"E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\07_experiments_v2\gcp_cloud_payload\gcp_v2_runner.py")
restart_sh = pathlib.Path(r"E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\07_experiments_v2\gcp_cloud_payload\fast_restart_runner.sh")
txt = runner.read_text(encoding="utf-8").replace("\r\n", "\n")

p_dk  = txt.index('    elif eng == "DUCKDB":')
p_end = txt.index('\n    elap = time.perf_counter() - t0', p_dk)
dk_blk = txt[p_dk:p_end]

# Replace DuckDB '/' float-promoting division with exact DECIMAL multiplication in BOTH M6_BASE and M6_OPT
old_expr = "ROUND((CASE WHEN risk_tier='HIGH' THEN 0.0175 WHEN risk_tier='MED' THEN 0.0125 ELSE 0.0085 END) + (credit_limit / 100000000.0), 6)"
new_expr = "ROUND((CASE WHEN risk_tier='HIGH' THEN CAST('0.0175' AS DECIMAL(12,8)) WHEN risk_tier='MED' THEN CAST('0.0125' AS DECIMAL(12,8)) ELSE CAST('0.0085' AS DECIMAL(12,8)) END) + (credit_limit * CAST('0.00000001' AS DECIMAL(12,8))), 6)"

assert old_expr in dk_blk or new_expr in dk_blk, "Could not locate M6 fee expression in DUCKDB block!"
dk_blk = dk_blk.replace(old_expr, new_expr)

# Ensure explicit temp_directory on /mnt/bench for 100M-row safety
dk_blk = dk_blk.replace(
    'dcon.execute("SET memory_limit = \'12GB\'; SET threads = 4;")',
    'dcon.execute("SET memory_limit = \'12GB\'; SET threads = 4; SET temp_directory = \'/mnt/bench/duck_tmp\';")'
)
dk_blk = dk_blk.replace(
    'd7.execute("SET memory_limit = \'12GB\'; SET threads = 4;")',
    'd7.execute("SET memory_limit = \'12GB\'; SET threads = 4; SET temp_directory = \'/mnt/bench/duck_tmp\';")'
)

clean_txt = txt[:p_dk] + dk_blk + txt[p_end:]
ast.parse(clean_txt)
runner.write_text(clean_txt, encoding="utf-8", newline="\n")

# --- PROVE EXACT 18967314.11 MATCH ON THE ACTUAL GCP 500K DATASET (seed=20260500) ---
GAMMA = math.log(0.20) / math.log(0.80)
rng_m = np.random.default_rng(20260001)
aid = np.arange(1, 50_001, dtype=np.int64)
df_m = pd.DataFrame({
    "acct_id": aid,
    "region_code": np.array(["APAC", "EMEA", "AMER", "LATAM"])[aid % 4],
    "risk_tier": np.array(["LOW", "MED", "HIGH"])[aid % 3],
    "credit_limit": np.char.mod("%.2f", rng_m.integers(10000, 500000, size=50_000) * 1.0),
    "active_flag": "Y"
})
rng_f = np.random.default_rng(20260500)
tx = np.arange(1, 500_001, dtype=np.int64)
sk_acct = np.clip((np.power(rng_f.random(500_000), GAMMA) * 50_000).astype(np.int64) + 1, 1, 50_000)
cents = rng_f.integers(2500, 500001, size=500_000, dtype=np.int64)
df_f = pd.DataFrame({"tx_id": tx, "acct_id": sk_acct, "amount": np.char.mod("%.2f", cents / 100.0)})

with duckdb.connect(":memory:") as con:
    con.execute("CREATE TABLE u_master (acct_id BIGINT, region_code VARCHAR, risk_tier VARCHAR, credit_limit DECIMAL(18,2), active_flag VARCHAR)")
    con.execute("CREATE TABLE u_fact (tx_id BIGINT, acct_id BIGINT, amount DECIMAL(18,2))")
    con.execute("INSERT INTO u_master SELECT acct_id, region_code, risk_tier, CAST(credit_limit AS DECIMAL(18,2)), active_flag FROM df_m")
    con.execute("INSERT INTO u_fact SELECT tx_id, acct_id, CAST(amount AS DECIMAL(18,2)) FROM df_f")

    m_fee = dict(con.execute(f"SELECT acct_id, CAST({new_expr} AS VARCHAR) FROM u_master").fetchall())
    con.create_function("fn_dk_fee_py", lambda a: m_fee.get(a, "0.010000"), [int], str)
    try:
        con.execute("CREATE TABLE u_m6_b (tx_id BIGINT, acct_id BIGINT, fee_amt DECIMAL(18,4))")
        con.execute("INSERT INTO u_m6_b SELECT tx_id, acct_id, ROUND(amount * CAST(fn_dk_fee_py(acct_id) AS DECIMAL(12,6)), 4) FROM u_fact")
        csum_b = float(con.execute("SELECT ROUND(SUM(fee_amt), 2) FROM u_m6_b").fetchone()[0])
    finally:
        con.remove_function("fn_dk_fee_py")

    con.execute("CREATE TABLE u_m6_o (tx_id BIGINT, acct_id BIGINT, fee_amt DECIMAL(18,4))")
    con.execute(f"INSERT INTO u_m6_o WITH lkp AS (SELECT acct_id, {new_expr} AS r FROM u_master) SELECT f.tx_id, f.acct_id, ROUND(f.amount * l.r, 4) FROM u_fact f JOIN lkp l ON f.acct_id=l.acct_id")
    csum_o = float(con.execute("SELECT ROUND(SUM(fee_amt), 2) FROM u_m6_o").fetchone()[0])

print(f"  [EXACT GCP SEED PROOF] Target PG/MySQL = 18967314.11 | DuckDB M6_BASE = {csum_b:.2f} | DuckDB M6_OPT = {csum_o:.2f}")
assert abs(csum_b - 18967314.11) == 0.0 and abs(csum_o - 18967314.11) == 0.0, f"Mismatch vs 18967314.11: {csum_b}, {csum_o}"

b64_payload = base64.b64encode(clean_txt.encode("utf-8")).decode("ascii")
boot_script = f"""#!/usr/bin/env bash
set -e
export FINOPS_BUCKET="cascade-sql-v4-msu-2026-finops-v2-lake"
exec > /var/log/finops_v2_fast_restart.log 2>&1

shutdown -c || true
shutdown -h +360 "FINOPS-V2 6h maximum billing cap" &

mkdir -p /mnt/gcs_lake /mnt/bench/stage /mnt/bench/results /mnt/bench/duck_tmp
mountpoint -q /mnt/gcs_lake || gcsfuse --implicit-dirs -o allow_other "${{FINOPS_BUCKET}}" /mnt/gcs_lake
systemctl start docker || true

pkill -f gcp_v2_runner.py || true
echo '{b64_payload}' | base64 -d > /root/gcp_v2_runner.py
nohup /opt/finops_venv/bin/python /root/gcp_v2_runner.py > /var/log/finops_v2_runner.out 2>&1 &
"""
restart_sh.write_text(boot_script, encoding="utf-8", newline="\n")
print(f"  [OK] Embedded verified Base64 runner (SHA-256={hashlib.sha256(runner.read_bytes()).hexdigest()[:16]})!")