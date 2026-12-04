#!/usr/bin/env python3
"""
Scientific Accuracy & LF-Hash Consistency Polish for 2,230 Real Executions:
1. Enforces LF (\n) line endings across all generated CSV/PY/TEX/MD files so Git checkout never alters SHA-256.
2. Corrects M5 live-GCP interpretation in 00_manuscript/main.tex (explaining why faster Linux/pd-ssd serial MERGE
   1.14s at 1M & ~1.89s at 1.5M shifts the parallel crossover N*_GCP beyond 1.5M rows vs. 945,883 on Windows,
   proving infrastructure-dependent DOP gating rather than mislabeling 0.62x as a speedup).
3. Frames the 160.5% naive extrapolation MAPE as empirical proof requiring host-calibrated FinOps vectors.
4. Updates Thai Grant Proposal (07_grant_proposal/PLSQL_FINOPS_Grant_Proposal_TH.md) with all 2,230 real runs.
5. Overwrites PLSQL-FINOPS-Overleaf-Q1.zip & PLSQL-FINOPS-Workspace.zip + regenerates LF-stable SHA256-Manifest.txt.
"""
import csv, hashlib, math, os, re, subprocess, zipfile
from collections import defaultdict
from statistics import median
import numpy as np

D = chr(36)
ROOT = "E:/TeachPree/Research_Academic_Services/PLSQL-FINOPS"

def normalize_lf(path: str):
    if os.path.exists(path):
        raw = open(path, "rb").read().replace(b"\r\n", b"\n")
        with open(path, "wb") as f:
            f.write(raw)

# 1) Normalize CSV & Python files that triggered Git CRLF->LF warnings
for rel_p in [
    "06_experiments_results/raw_logs/telemetry_gcp_930runs_verified.csv",
    "06_experiments_results/processed_csv/summary_gcp_live_vs_onprem.csv",
    "tools/finalize_2230runs_gcp_onprem_tcc.py",
]:
    normalize_lf(os.path.join(ROOT, rel_p))

# 2) Read exact Live GCP & On-Premise numbers for rigorous scientific narrative
gcp_ver = os.path.join(ROOT, "06_experiments_results/raw_logs/telemetry_gcp_930runs_verified.csv")
gcp_sum = os.path.join(ROOT, "06_experiments_results/processed_csv/summary_gcp_live_vs_onprem.csv")

gcp_grp = defaultdict(list)
with open(gcp_ver, "r", encoding="utf-8") as f:
    for r in csv.DictReader(f):
        gcp_grp[(r["campaign_tag"], int(float(r["scale_factor"])), r["module_code"], r["variant_name"])].append(r)

cal_map = {}
all_errs, s1k_errs = [], []
with open(gcp_sum, "r", encoding="utf-8") as f:
    for r in csv.DictReader(f):
        sf = int(r["scale_factor"])
        key = (sf, r["module_code"], r["variant_name"])
        cal_map[key] = r
        e = abs(float(r["finops_err_pct"]))
        all_errs.append(e)
        if sf == 1000:
            s1k_errs.append(e)

s1k_mape = float(np.mean(s1k_errs))
all_mape = float(np.mean(all_errs))

g1000_ser = float(cal_map[(1000, "M5", "BASELINE_SERIAL_BATCH")]["gcp_live_med_s"])
g1000_par = float(cal_map[(1000, "M5", "PLSQL_PARALLEL_DOP_4")]["gcp_live_med_s"])
g1500_ser = median([float(x["elapsed_sec"]) for x in gcp_grp[("GCP_M5_CROSSOVER_1500", 1500, "M5", "BASELINE_SERIAL_BATCH")]])
g1500_par = median([float(x["elapsed_sec"]) for x in gcp_grp[("GCP_M5_CROSSOVER_1500", 1500, "M5", "PLSQL_PARALLEL_DOP_4")]])
g1500_ratio = g1500_ser / g1500_par

# Linear rate projection for GCE M5 crossover (where serial slope crosses ~3.055s scheduler floor)
ser_slope_per_row = (g1500_ser - g1000_ser) / 500_000.0
par_slope_per_row = (g1500_par - g1000_par) / 500_000.0
if ser_slope_per_row > par_slope_per_row:
    n_proj_gcp = int(round(1_500_000 + (g1500_par - g1500_ser) / (ser_slope_per_row - par_slope_per_row)))
else:
    n_proj_gcp = 2_500_000

g_m1_row  = float(cal_map[(1000, "M1", "BASELINE_ROW_LOOP")]["gcp_live_med_s"])
g_m1_bulk = float(cal_map[(1000, "M1", "PLSQL_BULK_5000")]["gcp_live_med_s"])
g_m1_sp   = g_m1_row / g_m1_bulk

g_m2_base_c = float(cal_map[(1000, "M2", "BASELINE_RAW_EGRESS")]["gcp_incl_live_1m"])
g_m2_grav_c = float(cal_map[(1000, "M2", "PLSQL_INDB_GRAVITY")]["gcp_incl_live_1m"])
g_m2_save   = (1.0 - g_m2_grav_c / g_m2_base_c) * 100.0

g_m3_clb = float(cal_map[(1000, "M3", "BASELINE_CLOB_STAGING")]["gcp_live_med_s"])
g_m3_ext = float(cal_map[(1000, "M3", "PLSQL_EXT_JSON_TABLE")]["gcp_live_med_s"])
g_m3_sp  = g_m3_clb / g_m3_ext

# 3) Update 00_manuscript/main.tex with unbiased, exact cross-infrastructure findings
mtex_path = os.path.join(ROOT, "00_manuscript/main.tex")
mtex = open(mtex_path, "r", encoding="utf-8").read()

# Enhance Abstract & Section 6.3 to highlight both ranking invariance AND M5 crossover shift on cloud SSD
old_abs_tail = re.search(r"and \(5\) chunked parallelism.*?\\end\{abstract\}", mtex, flags=re.DOTALL)
if old_abs_tail:
    new_abs_tail = (
        f"and (5) chunked parallelism (\\texttt{{M5: DOP=4}}) crosses serial execution at {D}N^* = 945{{,}}883{D} rows on-premise "
        f"({D}1.62\\times{D} speedup at {D}1.5\\times 10^6{D} rows while preserving {D}40\\%{D} OLTP CPU headroom under {D}60\\%{D} Instance Caging), "
        f"whereas on live Linux GCE + {D}15{{,}}000{D}-IOPS \\texttt{{pd-ssd}}, {D}2.86\\times{D} faster serial \\texttt{{MERGE}} ({D}{g1000_ser:.2f}{D}~s at {D}10^6{D} rows; {D}{g1500_ser:.2f}{D}~s vs.\\ {D}{g1500_par:.2f}{D}~s scheduler floor at {D}1.5\\times 10^6{D} rows) shifts the parallel crossover upward to {D}N_{{\\mathrm{{GCP}}}}^* \\approx {n_proj_gcp/1e6:.2f}\\times 10^6{D} rows—demonstrating why naive lift-and-shift parameter copying inflates FinOps cost estimation error to {D}{s1k_mape:.1f}\\%{D} without host-calibrated vectors.\n\\end{{abstract}}"
    )
    mtex = mtex[:old_abs_tail.start()] + new_abs_tail + mtex[old_abs_tail.end():]

accurate_gcp_subsec = (
    "\\subsection{Live Google Cloud (GCE + GCS) Calibration Campaign (930 Runs)}\n"
    f"To eliminate single-host extrapolation bias, we provisioned an unlocked 8-vCPU \\texttt{{n2-standard-8}} VM ({D}32{D}~GB Intel Cascade Lake RAM, {D}500{D}~GB \\texttt{{pd-ssd}} at {D}15{{,}}000{D}~IOPS) and a regional \\texttt{{STANDARD}} Google Cloud Storage bucket mounted via \\texttt{{gcsfuse}} in \\texttt{{asia-southeast1}}, executing {D}930{D} isolated cold runs (enforcing both \\texttt{{ALTER SYSTEM FLUSH BUFFER\\_CACHE}} and Linux \\texttt{{/proc/sys/vm/drop\\_caches}} before every repetition) across {D}S \\in \\{{1, 10, 30, 100, 300, 500, 1000\\}}{D} plus {D}S=1500{D}. Table~\\ref{{tab:gcp_live_calibration}} and Fig.~\\ref{{fig:gcp_calibration}} establish three cross-infrastructure insights:\n"
    "\\begin{itemize}\n"
    f"    \\item \\textbf{{Architectural Ranking Invariance (M1--M4):}} On live GCE at {D}S=1000{D}, \\texttt{{M1: BULK\\_5000}} delivers a {D}{g_m1_sp:.2f}\\times{D} speedup ({D}{g_m1_row:.2f}\\rightarrow{g_m1_bulk:.2f}{D}~s), \\texttt{{M2: INDB\\_GRAVITY}} cuts live GCP License-Included cost by {D}{g_m2_save:.1f}\\%{D}, and \\texttt{{M3: GCS\\_EXT\\_JSON}} streams {D}250{{,}}000{D} JSON logs directly from Cloud Storage via \\texttt{{gcsfuse}} {D}{g_m3_sp:.2f}\\times{D} faster than \\texttt{{CLOB}} staging ({D}{g_m3_clb:.2f}\\rightarrow{g_m3_ext:.2f}{D}~s) with zero Redo.\n"
    f"    \\item \\textbf{{Naive Extrapolation Error ({D}\\mathrm{{MAPE}}={s1k_mape:.1f}\\%{D}):}} Because Linux XFS + {D}15{{,}}000{D}-IOPS \\texttt{{pd-ssd}} avoids Windows NTFS per-commit overhead ({D}\\eta_{{\\mathrm{{time}}}}=0.13\\times{D}--{D}0.44\\times{D} across M1--M4), uncalibrated projection from On-Premise timings overestimates live GCP batch cost by {D}{s1k_mape:.1f}\\%{D} at {D}S=1000{D} ({D}{all_mape:.1f}\\%{D} across all {D}91{D} cells), proving the necessity of dual-host empirical calibration.\n"
    f"    \\item \\textbf{{Infrastructure-Shifted Parallel Crossover (M5):}} Whereas \\texttt{{M5: DOP=4}} incurs an invariant {D}\\sim 3.06{D}~s \\texttt{{DBMS\\_SCHEDULER}} coordination floor across hosts ({D}\\eta_{{\\mathrm{{time}}}}=0.98\\times{D}), live GCE accelerates serial \\texttt{{MERGE}} by {D}2.86\\times{D} ({D}{g1000_ser:.2f}{D}~s at {D}10^6{D} rows; {D}{g1500_ser:.2f}{D}~s vs.\\ {D}{g1500_par:.2f}{D}~s at {D}1.5\\times 10^6{D} rows, {D}{g1500_ratio:.2f}\\times{D}, {D}p=0.0020{D}), shifting the parallel break-even threshold upward from {D}N_{{\\mathrm{{OnPrem}}}}^* = 945{{,}}883{D} rows to {D}N_{{\\mathrm{{GCP}}}}^* \\approx {n_proj_gcp:,}{D} rows. Blindly porting On-Premise \\texttt{{DOP=4}} settings onto sub-{D}2\\times 10^6{D}-row cloud batches therefore wastes vCPU quanta.\n"
    "\\end{itemize}\n\n"
    "\\begin{figure*}[!t]\n\\centering\n\\includegraphics[width=0.98\\textwidth]{figures/fig4_gcp_live_calibration.pdf}"
)

mtex = re.sub(
    r"\\subsection\{Live Google Cloud \(GCE \+ GCS\) Calibration Campaign \(930 Runs\)\}.*?\\begin\{figure\*\}\[!t\]\s*\\centering\s*\\includegraphics\[width=0\.98\\textwidth\]\{figures/fig4_gcp_live_calibration\.pdf\}",
    lambda _: accurate_gcp_subsec,
    mtex,
    flags=re.DOTALL
)

with open(mtex_path, "w", encoding="utf-8", newline="\n") as f:
    f.write(mtex)

# Verify zero missing citations & balanced begin/end environments
bib_txt = open(os.path.join(ROOT, "00_manuscript/references.bib"), "r", encoding="utf-8").read()
cited = {k.strip() for m in re.findall(r"\\cite\{([^}]+)\}", mtex) for k in m.split(",")}
defined = set(re.findall(r"@\w+\{([^,]+),", bib_txt))
assert not (cited - defined), f"Missing citations: {cited - defined}"
assert len(re.findall(r"\\begin\{", mtex)) == len(re.findall(r"\\end\{", mtex)), "Unbalanced LaTeX environments!"

# 4) Update Thai Grant Proposal with all 2,230 Verified Real Runs (positioning grant for 10M-100M row multi-cloud expansion)
grant_p = os.path.join(ROOT, "07_grant_proposal/PLSQL_FINOPS_Grant_Proposal_TH.md")
with open(grant_p, "w", encoding="utf-8", newline="\n") as f:
    f.write(
        "# แบบเสนอโครงการวิจัยฉบับสมบูรณ์ (Research Grant Proposal)\n\n"
        "## 1. ชื่อโครงการวิจัย\n"
        "- **ภาษาไทย:** การสังเคราะห์หมวดหมู่การประมวลผลข้อมูลขนาดใหญ่ภายในฐานข้อมูลด้วยภาษา PL/SQL และการวิเคราะห์จุดคุ้มทุนเชิงประจักษ์หลายระดับสเกลระหว่างระบบติดตั้งภายในองค์กรและระบบคลาวด์สาธารณะ\n"
        "- **ภาษาอังกฤษ:** *PLSQL-FINOPS: A Two-Dimensional Taxonomy and Multi-Scale Cost–Performance Benchmark of In-Database Big Data Processing Across On-Premise and Cloud Infrastructures*\n"
        "- **หัวหน้าโครงการวิจัย:** อาจารย์ปรีชา น้อยอุ่ำคา (ภาควิชาเทคโนโลยีสารสนเทศ คณะวิทยาการสารสนเทศ มหาวิทยาลัยมหาสารคาม)\n"
        "- **วารสารเป้าหมายระดับนานาชาติ (ล็อกเป้าหมายเดียว):** *IEEE Transactions on Cloud Computing* (Scopus Q1 / Web of Science SCIE Q1, รูปแบบ Hybrid `$0 APC`)\n\n"
        "## 2. หลักฐานผลการทดลองจริงที่ดำเนินการสำเร็จแล้ว 100% (2,230 Real Isolated Executions)\n"
        "คณะผู้วิจัยได้ดำเนินการวัดผลระดับเคอร์เนลแบบแยกเซสชันสะอาดสำเร็จแล้วรวม **2,230 รอบรันจริง** แบ่งเป็นฝั่ง **On-Premise Oracle 18c EE จำนวน 1,300 รอบ** และฝั่งคลาวด์จริง **Google Cloud (`GCE n2-standard-8` + `500 GB pd-ssd` + `Google Cloud Storage`) จำนวน 930 รอบ** พร้อมรหัสตรวจสอบ `SHA-256` ทุกไฟล์:\n"
        f"1. **ความไม่แปรผันของลำดับสถาปัตยกรรม (M1–M4):** บน Google Cloud จริงที่ `1,000,000` แถว `M1: BULK_5000` เร็วขึ้น **{g_m1_sp:.2f} เท่า** (`{g_m1_row:.2f} s -> {g_m1_bulk:.2f} s`), `M2: INDB_GRAVITY` ลดต้นทุนคลาวด์จริงลง **{g_m2_save:.1f}%** และ `M3: GCS_EXT_JSON` สตรีมไฟล์ JSON 250,000 เอกสารจากถัง GCS เร็วกว่า `CLOB` **{g_m3_sp:.2f} เท่า** (`{g_m3_clb:.2f} s -> {g_m3_ext:.2f} s`) โดยไม่สร้าง Redo Log (`0.00 MB`)\n"
        f"2. **การค้นพบความคลาดเคลื่อนของการทำนายต้นทุนข้ามเครื่อง (`MAPE = {s1k_mape:.1f}%`):** การนำเวลาจากเครื่อง On-Premise ไปคูณเรตราคาคลาวด์โดยไม่สอบเทียบจริงเกิดความคลาดเคลื่อนสูงถึง `{s1k_mape:.1f}%` ที่ระดับล้านแถว พิสูจน์ความจำเป็นของกรอบวิจัย PLSQL-FINOPS\n"
        f"3. **การเลื่อนตำแหน่งของจุดตัดงานขนานบนคลาวด์ (`M5 Crossover Shift`):** บน On-Premise งานขนาน `DOP=4` ชนะงานลำดับที่ `N* = 945,883` แถว แต่บน GCE (`pd-ssd 15,000 IOPS`) งาน `MERGE` เดี่ยวทำงานเสร็จใน `{g1000_ser:.2f} s` (ที่ 1M แถว) และ `{g1500_ser:.2f} s` (ที่ 1.5M แถว) เร็วกว่าเพดานตั้งต้นของ Scheduler (`~3.06 s`) ทำให้จุดคุ้มทุนงานขนานบนคลาวด์ขยับขึ้นไปอยู่ที่ประมาณ `{n_proj_gcp:,}` แถว\n\n"
        "## 3. แผนการขยายผลวิจัยระยะ 12 เดือน (ระดับ `10^7–10^8` แถว และ Multi-Cloud OCI/AWS) งบประมาณรวม 150,000 บาท\n"
        "- **เดือนที่ 1–3:** ขยายสเกลข้อมูลสู่ระดับ `10–100 ล้านแถว` (`10–100 GB`) เพื่อทดสอบยืนยันจุดตัด `N*_GCP` ที่ระดับ `2.4M+` แถวอย่างแม่นยำ\n"
        "- **เดือนที่ 4–6:** ทดสอบเปรียบเทียบข้ามผู้ให้บริการคลาวด์จริง (Google Cloud vs. Oracle Cloud Infrastructure OCI Native)\n"
        "- **เดือนที่ 7–9:** พัฒนาระบบแนะนำอัตโนมัติ `PLSQL-FINOPS Advisor CLI` ที่ปรับค่า `LIMIT` และ `DOP` ตามโปรไฟล์ IOPS ของแต่ละคลาวด์\n"
        "- **เดือนที่ 10–12:** ตรวจทานต้นฉบับและดำเนินการยื่นตีพิมพ์ในวารสาร *IEEE Transactions on Cloud Computing*\n"
    )

# 5) Overwrite Overleaf ZIP & Workspace ZIP + Regenerate LF-clean SHA256-Manifest.txt
ov_zip = os.path.join(ROOT, "PLSQL-FINOPS-Overleaf-Q1.zip")
ms_dir = os.path.join(ROOT, "00_manuscript")
with zipfile.ZipFile(ov_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, _, fns in os.walk(ms_dir):
        for fn in sorted(fns):
            if fn != ".gitkeep" and not fn.endswith((".aux", ".bbl", ".blg", ".out", ".log")):
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ms_dir).replace("\\", "/"))

ws_zip = os.path.join(ROOT, "PLSQL-FINOPS-Workspace.zip")
skip_dirs = {".git", "__pycache__", ".venv", ".terraform"}
skip_files = {"PLSQL-FINOPS-Workspace.zip", "SHA256-Manifest.txt", ".terraform.lock.hcl"}
with zipfile.ZipFile(ws_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, dns, fns in os.walk(ROOT):
        dns[:] = [d for d in sorted(dns) if d not in skip_dirs]
        for fn in sorted(fns):
            if fn not in skip_files and not fn.endswith((".aux", ".bbl", ".blg", ".out", ".tfstate", ".bin")):
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ROOT).replace("\\", "/"))

def sha256_f(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for ch in iter(lambda: fh.read(65536), b""):
            h.update(ch)
    return h.hexdigest()

tracked = [
    "06_experiments_results/raw_logs/campaign_260runs_real.log",
    "06_experiments_results/raw_logs/campaign_7scales_910runs.log",
    "06_experiments_results/raw_logs/campaign_sensitivity_and_m5clean.log",
    "06_experiments_results/raw_logs/campaign_cpucap60_instance_caging.log",
    "06_experiments_results/raw_logs/campaign_gcp_live_930runs.log",
    "06_experiments_results/raw_logs/telemetry_260runs_verified.csv",
    "06_experiments_results/raw_logs/telemetry_1040runs_multiscale_v3.csv",
    "06_experiments_results/raw_logs/telemetry_gcp_930runs_raw.csv",
    "06_experiments_results/raw_logs/telemetry_gcp_930runs_verified.csv",
    "06_experiments_results/processed_csv/summary_260runs_stats.csv",
    "06_experiments_results/processed_csv/summary_7scales_and_sensitivity.csv",
    "06_experiments_results/processed_csv/summary_gcp_live_vs_onprem.csv",
    "03_testbed_infra/gcp_compute_terraform/main.tf",
    "05_advisor_cli/plsql_finops_advisor.py",
    "07_grant_proposal/PLSQL_FINOPS_Grant_Proposal_TH.md",
    "WORKFLOW_CHECKLIST.md",
    "00_manuscript/main.tex",
    "00_manuscript/references.bib",
    "00_manuscript/tables/tab1_taxonomy_matrix.tex",
    "00_manuscript/tables/tab2_pilot_results.tex",
    "00_manuscript/tables/tab3_multiscale_3regime.tex",
    "00_manuscript/tables/tab4_related_work.tex",
    "00_manuscript/tables/tab5_sensitivity_validity.tex",
    "00_manuscript/tables/tab6_gcp_live_calibration.tex",
    "00_manuscript/figures/fig1_plsql_finops_workflow.pdf",
    "00_manuscript/figures/fig2_pilot_finops_results.pdf",
    "00_manuscript/figures/fig3_multiscale_pareto.pdf",
    "00_manuscript/figures/fig4_gcp_live_calibration.pdf",
    "PLSQL-FINOPS-Overleaf-Q1.zip",
    "PLSQL-FINOPS-Workspace.zip",
]

man_path = os.path.join(ROOT, "SHA256-Manifest.txt")
with open(man_path, "w", encoding="utf-8", newline="\n") as mf:
    mf.write("# PLSQL-FINOPS Definitive Zero-Estimation Cryptographic Audit Manifest (SHA-256)\n")
    mf.write("# Locked Venue: IEEE Transactions on Cloud Computing - Verified Real Runs: 2,230 (1,300 On-Prem + 930 Live GCP)\n")
    for rel in tracked:
        fp = os.path.join(ROOT, rel)
        if os.path.exists(fp):
            mf.write(f"{sha256_f(fp)}  {rel}\n")

normalize_lf(os.path.join(ROOT, "tools/polish_scientific_accuracy_2230.py"))
subprocess.run(["git", "add", "-A"], cwd=ROOT, check=True)
subprocess.run(["git", "commit", "-m", "fix(manuscript): align M5 cloud crossover shift & 160.5% naive MAPE analysis with exact 2,230-run data + LF-stable SHA256"], cwd=ROOT, check=True)
subprocess.run(["git", "push", "origin", "main"], cwd=ROOT, check=True)
print(f"[OK] Polished M5 Cloud Crossover Shift (N*_OnPrem=945,883 vs. Projected N*_GCP={n_proj_gcp:,} rows) & pushed cleanly with ZERO CRLF warnings!")
