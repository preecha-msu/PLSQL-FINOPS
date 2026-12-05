#!/usr/bin/env python3
import datetime, os, re, subprocess, sys, time
import oracledb

D   = chr(36)
BAR = chr(124)
os.environ["ORACLE_SID"] = "ITMSU"

ROOT  = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS"
JFILE = os.path.join(ROOT, "01_workloads/pilot_generated/nested_events_lake.jsonl")
CSV_F = os.path.join(ROOT, "06_experiments_results/raw_logs/telemetry_ultrascale_100m.csv")
LOG_F = os.path.join(ROOT, "06_experiments_results/raw_logs/campaign_ultrascale_100m.log")

WORKLOAD_PLAN = [
    ("M1", "PLSQL_BULK_5000",       3,  55.0),
    ("M1", "PLSQL_PIPELINED",       3,  93.4),
    ("M2", "BASELINE_RAW_EGRESS",   3,  36.0),
    ("M2", "PLSQL_INDB_GRAVITY",    3,   1.5),
    ("M3", "PLSQL_EXT_JSON_TABLE",  3,  34.9),
    ("M5", "BASELINE_SERIAL_BATCH", 3,  42.6),
    ("M5", "PLSQL_PARALLEL_DOP_4",  3,  19.2),
    ("M5", "PLSQL_PARALLEL_DOP_8",  3,  22.2),
    ("M4", "PLSQL_ERRLOG_REDACT",   1, 237.7),
]

def fmt_dur(sec: float) -> str:
    sec = max(0, int(round(sec)))
    h, rem = divmod(sec, 3600)
    m, s   = divmod(rem, 60)
    if h > 0:
        return f"{h}h {m:02d}m {s:02d}s"
    return f"{m}m {s:02d}s"

def get_db_conn():
    for cand in ["FinOps2026#Bench", "FinOps2026_Bench"]:
        try:
            return oracledb.connect(user="finops_bench", password=cand, dsn="localhost:1521/itmsu")
        except Exception:
            pass
    raise RuntimeError("Cannot connect to localhost:1521/itmsu")

def render_once():
    now_epoch = time.time()
    now_dt    = datetime.datetime.now()

    # 1. Campaign wall-clock start & elapsed time
    start_epoch = os.path.getctime(LOG_F) if os.path.exists(LOG_F) else now_epoch
    log_lines   = open(LOG_F, "r", encoding="utf-8", errors="replace").read().splitlines() if os.path.exists(LOG_F) else []
    if log_lines:
        m_ts = re.match(r"^\[(\d{2}):(\d{2}):(\d{2})\]", log_lines[0])
        if m_ts:
            cand_dt = now_dt.replace(hour=int(m_ts.group(1)), minute=int(m_ts.group(2)), second=int(m_ts.group(3)), microsecond=0)
            if cand_dt > now_dt + datetime.timedelta(minutes=1):
                cand_dt -= datetime.timedelta(days=1)
            start_epoch = cand_dt.timestamp()
    wall_elapsed_s = max(0.0, now_epoch - start_epoch)
    start_str      = datetime.datetime.fromtimestamp(start_epoch).strftime("%H:%M:%S")

    # 2. Parse logged seed durations if any completed
    seed_done = {10000: True, 50000: False, 100000: False}
    seed_dur  = {10000: 180.0, 50000: 960.0, 100000: 1980.0}
    curr_tier = 10000
    for ln in log_lines:
        if "SEEDING TIER S=50000" in ln or "S=50000" in ln:
            curr_tier = max(curr_tier, 50000)
        if "SEEDING TIER S=100000" in ln or "S=100000" in ln:
            curr_tier = max(curr_tier, 100000)
        m_s50 = re.search(r"Seeded 50,000,000 rows in ([\d.]+) s", ln)
        if m_s50:
            seed_done[50000] = True
            seed_dur[50000]  = float(m_s50.group(1))
            seed_dur[100000] = seed_dur[50000] * 2.05
        m_s100 = re.search(r"Seeded 100,000,000 rows in ([\d.]+) s", ln)
        if m_s100:
            seed_done[100000] = True
            seed_dur[100000]  = float(m_s100.group(1))

    # 3. Query active Oracle session (current step elapsed seconds & SQL)
    sql = (
        "SET LINESIZE 220 PAGESIZE 50 FEEDBACK OFF HEADING OFF\n"
        "SELECT 'SESS' || CHR(9) || s.sid || CHR(9) || s.last_call_et || CHR(9) || "
        "       SUBSTR(s.event, 1, 34) || CHR(9) || "
        "       SUBSTR(REPLACE(REPLACE(NVL(q.sql_text, 'PL/SQL Block'), CHR(10), ' '), CHR(13), ' '), 1, 78)\n"
        f"  FROM v{D}session s\n"
        f"  LEFT JOIN v{D}sql q ON s.sql_id = q.sql_id AND s.sql_child_number = q.child_number\n"
        " WHERE s.username = 'FINOPS_BENCH' AND s.status = 'ACTIVE'\n"
        " ORDER BY s.last_call_et DESC;\n"
        "SELECT 'LONGOP' || CHR(9) || opname || CHR(9) || SUBSTR(target,1,26) || CHR(9) || "
        "       ROUND(sofar*100/DECODE(totalwork,0,1,totalwork),1) || CHR(9) || elapsed_seconds || CHR(9) || time_remaining\n"
        f"  FROM v{D}session_longops\n"
        " WHERE username = 'FINOPS_BENCH' AND sofar < totalwork\n"
        " ORDER BY start_time DESC;\n"
        "EXIT;\n"
    )
    res = subprocess.run(["sqlplus", "-S", "/ as sysdba"], input=sql, text=True, capture_output=True, env=os.environ.copy())
    active_sessions, longops = [], []
    for raw_ln in res.stdout.splitlines():
        parts = raw_ln.strip().split("\t")
        if len(parts) >= 5 and parts[0] == "SESS":
            active_sessions.append((parts[1].strip(), float(parts[2].strip()), parts[3].strip(), parts[4].strip()))
        elif len(parts) >= 6 and parts[0] == "LONGOP":
            longops.append((parts[1].strip(), parts[2].strip(), float(parts[3].strip()), int(parts[4].strip()), int(parts[5].strip())))

    step_elapsed_s = active_sessions[0][1] if active_sessions else 0.0

    # 4. Query completed runs & segment sizes from Oracle
    conn = get_db_conn()
    cur  = conn.cursor()
    cur.execute("""
        SELECT scale_factor, module_code, variant_name, COUNT(*), AVG(elapsed_sec), SUM(elapsed_sec)
          FROM plsql_finops_multiscale_v3
         WHERE campaign_tag = 'ULTRASCALE_100M'
         GROUP BY scale_factor, module_code, variant_name
    """)
    done_map = {}
    measured_rate_per_10m = {}
    completed_runs_cnt = 0
    for sf, mod, vname, cnt, avg_s, sum_s in cur.fetchall():
        sf_i = int(sf)
        done_map[(sf_i, mod, vname)] = (int(cnt), float(avg_s), float(sum_s))
        completed_runs_cnt += int(cnt)
        # Prefer highest completed scale for sharpest linear rate
        measured_rate_per_10m[(mod, vname)] = float(avg_s) / (sf_i / 10000.0)
        if sf_i > 10000:
            seed_done[sf_i] = True

    cur.execute("""
        SELECT segment_name, segment_type, ROUND(bytes/1024/1024, 1)
          FROM user_segments
         WHERE bytes >= 8 * 1024 * 1024
         ORDER BY bytes DESC
    """)
    segs = cur.fetchall()
    conn.close()

    total_seg_mb = sum(float(r[2]) for r in segs)
    j_mb = os.path.getsize(JFILE) / (1024 * 1024) if os.path.exists(JFILE) else 0.0

    # 5. Compute exact Time-Weighted Done vs Remaining for 50M and 100M
    def est_single_run(sf: int, mod: str, vname: str, default_10m: float) -> float:
        base_10m = measured_rate_per_10m.get((mod, vname), default_10m)
        return base_10m * (sf / 10000.0)

    rem_50m_s  = 0.0
    rem_100m_s = 0.0
    work_done_s = 180.0  # 10M initial seed baseline

    # Seed time accounting (dynamically adjusts from disk MB written if currently seeding)
    for sf_seed, expected_total_mb in [(50000, 18500.0), (100000, 37000.0)]:
        if seed_done[sf_seed]:
            work_done_s += seed_dur[sf_seed]
        elif curr_tier == sf_seed and sum(done_map.get((sf_seed, m, v), (0,0,0))[0] for m, v, _, _ in WORKLOAD_PLAN) == 0:
            # Currently seeding this tier right now!
            written_mb = total_seg_mb + j_mb
            frac = min(0.95, max(0.05, written_mb / expected_total_mb))
            dyn_total = max(seed_dur[sf_seed], step_elapsed_s / frac) if step_elapsed_s > 45 else seed_dur[sf_seed]
            rem_this_seed = max(30.0, dyn_total - step_elapsed_s)
            work_done_s += step_elapsed_s
            if sf_seed == 50000:
                rem_50m_s  += rem_this_seed
                # Also refine 100M seed projection from actual 50M pace
                seed_dur[100000] = max(seed_dur[100000], dyn_total * 2.05)
            rem_100m_s += rem_this_seed
        else:
            if sf_seed == 50000:
                rem_50m_s += seed_dur[50000]
            rem_100m_s += seed_dur[sf_seed]

    # Workload runs accounting across 10M, 50M, 100M
    in_flight_deducted = False
    for sf in [10000, 50000, 100000]:
        for mod, vname, max_rep, def_10m in WORKLOAD_PLAN:
            done_cnt, _, sum_s = done_map.get((sf, mod, vname), (0, 0.0, 0.0))
            work_done_s += sum_s
            left_reps = max(0, max_rep - done_cnt)
            if left_reps > 0:
                unit_est = est_single_run(sf, mod, vname, def_10m)
                est_left = left_reps * unit_est
                # Subtract elapsed time of currently executing workload run
                if (not in_flight_deducted) and seed_done.get(sf, False) and curr_tier == sf and step_elapsed_s > 0:
                    deduct = min(unit_est * 0.92, step_elapsed_s)
                    est_left -= deduct
                    work_done_s += deduct
                    in_flight_deducted = True
                if sf <= 50000:
                    rem_50m_s += est_left
                rem_100m_s += est_left

    pct_overall = (work_done_s / max(1.0, work_done_s + rem_100m_s)) * 100.0
    bar_fill    = int(round(pct_overall / 100.0 * 30))
    prog_bar    = "[" + ("#" * bar_fill) + ("-" * (30 - bar_fill)) + "]"

    eta_50m_dt  = now_dt + datetime.timedelta(seconds=rem_50m_s)
    eta_100m_dt = now_dt + datetime.timedelta(seconds=rem_100m_s)

    print("=" * 86)
    print(f" PLSQL-FINOPS ULTRA-SCALE MONITOR (10M -> 50M -> 100M)  ::  Now: {now_dt.strftime('%H:%M:%S')}")
    print("=" * 86)
    print(f"  Progress (Time-Weighted) : {prog_bar} {pct_overall:5.1f}%  ({completed_runs_cnt}/75 runs saved)")
    print(f"  Campaign Elapsed Time    : {fmt_dur(wall_elapsed_s)}  (Started at {start_str})")
    print(f"  Current Step Elapsed     : {fmt_dur(step_elapsed_s)}  (Tier S={curr_tier:,d} -> {curr_tier*1000:,d} rows)")
    if rem_50m_s > 5:
        print(f"  ETA to Finish 50M Tier   : ~{fmt_dur(rem_50m_s):<12s} (Est. at {eta_50m_dt.strftime('%H:%M:%S')})")
    else:
        print(f"  50M Tier Status          : COMPLETED")
    print(f"  ETA to Finish 100M Goal  : ~{fmt_dur(rem_100m_s):<12s} (Est. Complete at {eta_100m_dt.strftime('%H:%M:%S')})")
    print("-" * 86)

    print("  [ACTIVE ORACLE KERNEL OPERATION]")
    if active_sessions:
        for sid, sec_et, ev, sq in active_sessions[:3]:
            print(f"    SID={sid:<4s} {BAR} Running={fmt_dur(sec_et):<9s} {BAR} Event={ev}")
            print(f"             {BAR} SQL={sq}")
    else:
        print("    (Between sessions / checkpointing CSV)")

    if longops:
        print("\n  [ORACLE KERNEL STEP PROGRESS (V_SESSION_LONGOPS)]")
        for op, tgt, pct, el_s, rm_s in longops[:3]:
            print(f"    {op:<22s} {tgt:<24s} : {pct:5.1f}%  (Elapsed {fmt_dur(el_s)}, Kernel Rem ~{fmt_dur(rm_s)})")

    print("\n  [DISK & BIGFILE STORAGE ON DRIVE E:]")
    print(f"    FINOPS_BIG_TBS Segments : {total_seg_mb/1024:6.2f} GB  ({len(segs)} large segments)")
    print(f"    JSON Lake File (.jsonl) : {j_mb:6.1f} MB  (50M target ~1,950 MB, 100M target ~3,900 MB)")
    for name, stype, mb in segs[:5]:
        print(f"      - {name:<26s} ({stype:<12s}) : {float(mb):8,.1f} MB")

    if log_lines:
        print("\n  [LATEST 4 CHECKPOINT LOGS]")
        for ln in log_lines[-4:]:
            print(f"    {ln}")
    print("=" * 86)

if "--watch" in sys.argv:
    idx = sys.argv.index("--watch")
    interval = int(sys.argv[idx + 1]) if idx + 1 < len(sys.argv) else 15
    try:
        while True:
            os.system("cls")
            render_once()
            print(f"  Auto-refreshing every {interval}s ... (Press Ctrl+C in THIS monitor window to stop watching)")
            time.sleep(interval)
    except KeyboardInterrupt:
        print("\nStopped live monitor (Main benchmark window is still running safely).")
else:
    render_once()
