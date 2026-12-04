import hashlib, os, zipfile

ROOT = os.path.abspath(".")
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
            if fn not in skip_files and not fn.endswith((".aux", ".bbl", ".blg", ".out", ".tfstate")):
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
    "06_experiments_results/raw_logs/telemetry_260runs_verified.csv",
    "06_experiments_results/raw_logs/telemetry_1040runs_multiscale_v3.csv",
    "06_experiments_results/processed_csv/summary_260runs_stats.csv",
    "06_experiments_results/processed_csv/summary_7scales_and_sensitivity.csv",
    "01_workloads/setup_multiscale_7tiers.sql",
    "03_testbed_infra/gcp_compute_terraform/main.tf",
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
man_path = os.path.join(ROOT, "SHA256-Manifest.txt")
with open(man_path, "w", encoding="utf-8", newline="\n") as mf:
    mf.write("# PLSQL-FINOPS Zero-Estimation Cryptographic Audit Manifest (SHA-256)\n")
    mf.write("# Locked Venue: IEEE Transactions on Cloud Computing | Verified On-Premise Runs: 1,300 + Validated GCP HCL2\n")
    for rel in tracked:
        fp = os.path.join(ROOT, rel.replace("/", os.sep))
        if os.path.exists(fp):
            mf.write(f"{sha256_f(fp)}  {rel}\n")
print("[OK] Updated SHA-256 for main.tf:", sha256_f(os.path.join(ROOT, "03_testbed_infra/gcp_compute_terraform/main.tf")))