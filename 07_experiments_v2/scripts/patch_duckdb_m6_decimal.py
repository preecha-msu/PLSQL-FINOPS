import pathlib, duckdb

runner = pathlib.Path(r"E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\07_experiments_v2\gcp_cloud_payload\gcp_v2_runner.py")
txt = runner.read_text(encoding="utf-8").replace("\r\n", "\n")

# Locate elif spec == "M6_BASE": inside DUCKDB section and replace cleanly up to elif spec == "M6_OPT":
dk_pos = txt.index('elif eng == "DUCKDB":')
m6b_pos = txt.index('                elif spec == "M6_BASE":', dk_pos)
m6o_pos = txt.index('                elif spec == "M6_OPT":', m6b_pos)

new_m6b = '''                elif spec == "M6_BASE":
                    m_fee = dict(dcon.execute("SELECT acct_id, CAST(ROUND((CASE WHEN risk_tier='HIGH' THEN 0.0175 WHEN risk_tier='MED' THEN 0.0125 ELSE 0.0085 END) + (credit_limit / 100000000.0), 6) AS VARCHAR) FROM u_master").fetchall())
                    def py_dk_fee(aid: int) -> str:
                        return m_fee.get(aid, "0.010000")
                    dcon.create_function("fn_dk_fee_py", py_dk_fee, [int], str)
                    dcon.execute("CREATE OR REPLACE TABLE u_m6_out (tx_id BIGINT, acct_id BIGINT, fee_amt DECIMAL(18,4))")
                    dcon.execute("INSERT INTO u_m6_out SELECT tx_id, acct_id, ROUND(amount * CAST(fn_dk_fee_py(acct_id) AS DECIMAL(12,6)), 4) FROM u_fact")
                    rows_out, csum = dcon.execute("SELECT COUNT(*), ROUND(SUM(fee_amt),2) FROM u_m6_out").fetchone()
'''

patched = txt[:m6b_pos] + new_m6b + txt[m6o_pos:]
runner.write_text(patched, encoding="utf-8", newline="\n")

# Local 500,000-row exact parity proof (verifies 0.0000 drift against M6_OPT before uploading!)
con = duckdb.connect(":memory:")
con.execute("CREATE TABLE u_master AS SELECT i AS acct_id, CASE WHEN i%3=0 THEN 'HIGH' WHEN i%3=1 THEN 'MED' ELSE 'LOW' END AS risk_tier, CAST(10000 + (i*7919)%490000 AS DECIMAL(18,2)) AS credit_limit FROM range(1, 50001) t(i)")
con.execute("CREATE TABLE u_fact AS SELECT i AS tx_id, (i%50000)+1 AS acct_id, CAST(25.00 + ((i*137)%497500) / 100.0 AS DECIMAL(18,2)) AS amount FROM range(1, 500001) t(i)")

con.execute("CREATE TABLE u_m6_opt_t (tx_id BIGINT, acct_id BIGINT, fee_amt DECIMAL(18,4))")
con.execute("INSERT INTO u_m6_opt_t WITH lkp AS (SELECT acct_id, ROUND((CASE WHEN risk_tier='HIGH' THEN 0.0175 WHEN risk_tier='MED' THEN 0.0125 ELSE 0.0085 END) + (credit_limit / 100000000.0), 6) AS r FROM u_master) SELECT f.tx_id, f.acct_id, ROUND(f.amount * l.r, 4) FROM u_fact f JOIN lkp l ON f.acct_id=l.acct_id")
s_opt = float(con.execute("SELECT ROUND(SUM(fee_amt), 2) FROM u_m6_opt_t").fetchone()[0])

m_fee = dict(con.execute("SELECT acct_id, CAST(ROUND((CASE WHEN risk_tier='HIGH' THEN 0.0175 WHEN risk_tier='MED' THEN 0.0125 ELSE 0.0085 END) + (credit_limit / 100000000.0), 6) AS VARCHAR) FROM u_master").fetchall())
con.create_function("fn_dk_fee_py", lambda aid: m_fee.get(aid, "0.010000"), [int], str)
con.execute("CREATE TABLE u_m6_base_t (tx_id BIGINT, acct_id BIGINT, fee_amt DECIMAL(18,4))")
con.execute("INSERT INTO u_m6_base_t SELECT tx_id, acct_id, ROUND(amount * CAST(fn_dk_fee_py(acct_id) AS DECIMAL(12,6)), 4) FROM u_fact")
s_base = float(con.execute("SELECT ROUND(SUM(fee_amt), 2) FROM u_m6_base_t").fetchone()[0])

print(f"  [LOCAL 500K PROOF] M6_OPT={s_opt:.2f} vs M6_BASE={s_base:.2f} | Drift={abs(s_opt - s_base):.4f}")
assert abs(s_opt - s_base) == 0.0, f"Drift detected: {s_opt} vs {s_base}"
print("  [OK] Patched gcp_v2_runner.py cleanly with 0.0000 Base-10 Decimal drift!")