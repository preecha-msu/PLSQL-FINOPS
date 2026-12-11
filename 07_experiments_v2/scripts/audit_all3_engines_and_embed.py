import ast, base64, hashlib, pathlib

runner = pathlib.Path(r"E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\07_experiments_v2\gcp_cloud_payload\gcp_v2_runner.py")
restart_sh = pathlib.Path(r"E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\07_experiments_v2\gcp_cloud_payload\fast_restart_runner.sh")
txt = runner.read_text(encoding="utf-8").replace("\r\n", "\n")

# Isolate run_single_spec and inspect all 3 engine blocks
p_fn = txt.index("def run_single_spec(")
p_pg = txt.index('    if eng == "POSTGRES":', p_fn)
p_my = txt.index('    elif eng == "MYSQL":', p_pg)
p_dk = txt.index('    elif eng == "DUCKDB":', p_my)
p_end = txt.index('\n    elap = time.perf_counter() - t0', p_dk)

pg_blk = txt[p_pg:p_my]
my_blk = txt[p_my:p_dk]
dk_blk = txt[p_dk:p_end]

# Repair POSTGRES M6_BASE if dcon leaked into it earlier
if "dcon" in pg_blk:
    print("  [FOUND ROOT CAUSE] Removing leaked 'dcon' block inside POSTGRES M6_BASE!")
    pg_m6b = pg_blk.index('            elif spec == "M6_BASE":')
    pg_m6o = pg_blk.index('            elif spec == "M6_OPT":', pg_m6b)
    clean_pg_m6b = (
        '            elif spec == "M6_BASE":\n'
        '                con.execute("TRUNCATE TABLE u_m6_out")\n'
        '                con.execute("INSERT INTO u_m6_out SELECT tx_id, acct_id, ROUND(amount * fn_pg_fee_uncached(acct_id), 4) FROM u_fact")\n'
        '                rows_out, csum = con.execute("SELECT COUNT(*), ROUND(SUM(fee_amt),2) FROM u_m6_out").fetchone()\n'
    )
    pg_blk = pg_blk[:pg_m6b] + clean_pg_m6b + pg_blk[pg_m6o:]

# Repair MYSQL M6_BASE if dcon leaked into it earlier
if "dcon" in my_blk:
    print("  [FOUND ROOT CAUSE] Removing leaked 'dcon' block inside MYSQL M6_BASE!")
    my_m6b = my_blk.index('                elif spec == "M6_BASE":')
    my_m6o = my_blk.index('                elif spec == "M6_OPT":', my_m6b)
    clean_my_m6b = (
        '                elif spec == "M6_BASE":\n'
        '                    cur.execute("TRUNCATE TABLE u_m6_out")\n'
        '                    cur.execute("INSERT INTO u_m6_out SELECT tx_id, acct_id, ROUND(amount * fn_my_fee_uncached(acct_id), 4) FROM u_fact")\n'
        '                    cur.execute("SELECT COUNT(*), ROUND(SUM(fee_amt),2) FROM u_m6_out")\n'
        '                    rows_out, csum = cur.fetchone()\n'
    )
    my_blk = my_blk[:my_m6b] + clean_my_m6b + my_blk[my_m6o:]

clean_txt = txt[:p_pg] + pg_blk + my_blk + dk_blk + txt[p_end:]
ast.parse(clean_txt)

# Strict cross-engine variable isolation assertions
assert "dcon" not in pg_blk and "pymysql" not in pg_blk, "Cross-engine leak remaining in POSTGRES!"
assert "dcon" not in my_blk and "psycopg" not in my_blk, "Cross-engine leak remaining in MYSQL!"
assert "pymysql" not in dk_blk and "psycopg" not in dk_blk, "Cross-engine leak remaining in DUCKDB!"
for blk_name, blk_s in [("POSTGRES", pg_blk), ("MYSQL", my_blk), ("DUCKDB", dk_blk)]:
    for sp in ["M1_BASE","M1_OPT","M2_BASE","M2_OPT","M3_BASE","M3_OPT","M4_BASE","M4_OPT","M5_BASE","M5_OPT","M6_BASE","M6_OPT","M7_BASE","M7_OPT"]:
        assert sp in blk_s, f"Missing {sp} in {blk_name}!"

runner.write_text(clean_txt, encoding="utf-8", newline="\n")
sha_r = hashlib.sha256(runner.read_bytes()).hexdigest()[:16]

# Embed base64 directly inside fast_restart_runner.sh to bypass any GCS HTTP caching 100%!
b64_payload = base64.b64encode(clean_txt.encode("utf-8")).decode("ascii")
boot_script = f"""#!/usr/bin/env bash
set -e
export FINOPS_BUCKET="cascade-sql-v4-msu-2026-finops-v2-lake"
exec > /var/log/finops_v2_fast_restart.log 2>&1

shutdown -c || true
shutdown -h +360 "FINOPS-V2 6h maximum billing cap" &

mkdir -p /mnt/gcs_lake /mnt/bench/stage /mnt/bench/results
mountpoint -q /mnt/gcs_lake || gcsfuse --implicit-dirs -o allow_other "${{FINOPS_BUCKET}}" /mnt/gcs_lake
systemctl start docker || true

pkill -f gcp_v2_runner.py || true
echo '{b64_payload}' | base64 -d > /root/gcp_v2_runner.py
nohup /opt/finops_venv/bin/python /root/gcp_v2_runner.py > /var/log/finops_v2_runner.out 2>&1 &
"""
restart_sh.write_text(boot_script, encoding="utf-8", newline="\n")
print(f"  [AUDIT 100% CLEAN] All 3 engine blocks x 14 specs isolated & verified! Embedded SHA-256={sha_r} ({len(boot_script):,} bytes)")