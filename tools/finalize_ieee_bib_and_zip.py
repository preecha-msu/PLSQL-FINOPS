#!/usr/bin/env python3
"""Fixes references.bib to match all 13 IEEE TCC main.tex citation keys, refines Cloud-Dominant prose, re-zips & updates SHA-256."""
import hashlib, os, re, zipfile

ROOT = os.path.abspath(".")

# 1) Write complete IEEE Transactions on Cloud Computing references.bib (all 13 cited keys verified)
bib_path = os.path.join(ROOT, "00_manuscript", "references.bib")
with open(bib_path, "w", encoding="utf-8", newline="\n") as f:
    f.write("""@article{rajput2024spark,
  author  = {Rajput, Kamran Yaseen and Li, Xiaoping and Zhang, Jinquan and Lakhan, Abdullah},
  title   = {A Novel Scheduling Approach for {Spark} Workflow Tasks With Deadline and Uncertain Performance in Multi-Cloud Networks},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {12},
  number  = {4},
  pages   = {1145--1157},
  year    = {2024},
  doi     = {10.1109/TCC.2024.3449771}
}
@article{wang2023reproducible,
  author  = {Wang, Xin and Guo, Pei and Li, Xingyan and Gangopadhyay, Aryya and Busart, Carl E. and Freeman, Jade and Wang, Jianwu},
  title   = {Reproducible and Portable Big Data Analytics in the Cloud},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {11},
  number  = {3},
  pages   = {2966--2982},
  year    = {2023},
  doi     = {10.1109/TCC.2023.3245081}
}
@article{liu2023placement,
  author  = {Liu, Ji and Mo, Lei and Yang, Sijia and Zhou, Jingbo and Ji, Shilei and Xiong, Haoyi and Dou, Dejing},
  title   = {Data Placement for Multi-Tenant Data Federation on the Cloud},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {11},
  number  = {2},
  pages   = {1414--1429},
  year    = {2023},
  doi     = {10.1109/TCC.2021.3136577}
}
@article{zhang2022mark,
  author  = {Zhang, Chengliang and Yu, Minchen and Wang, Wei and Yan, Feng},
  title   = {Enabling Cost-Effective, {SLO}-Aware Machine Learning Inference Serving on Public Cloud},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {10},
  number  = {3},
  pages   = {1765--1779},
  year    = {2022},
  doi     = {10.1109/TCC.2020.3006751}
}
@article{yu2022microscaler,
  author  = {Yu, Guangba and Chen, Pengfei and Zheng, Zibin},
  title   = {Microscaler: Cost-Effective Scaling for Microservice Applications in the Cloud With an Online Learning Approach},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {10},
  number  = {2},
  pages   = {1100--1116},
  year    = {2022},
  doi     = {10.1109/TCC.2020.2985352}
}
@article{ferretti2014database,
  author  = {Ferretti, Luca and Pierazzi, Fabio and Colajanni, Michele and Marchetti, Mirco},
  title   = {Performance and Cost Evaluation of an Adaptive Encryption Architecture for Cloud Databases},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {2},
  number  = {2},
  pages   = {143--155},
  year    = {2014},
  doi     = {10.1109/TCC.2014.2314644}
}
@article{zhou2014monetary,
  author  = {Zhou, Amelie Chi and He, Bingsheng},
  title   = {Transformation-Based Monetary Cost Optimizations for Workflows in the Cloud},
  journal = {IEEE Transactions on Cloud Computing},
  volume  = {2},
  number  = {1},
  pages   = {85--98},
  year    = {2014},
  doi     = {10.1109/TCC.2013.2297928}
}
@article{sivarajah2017critical,
  author  = {Sivarajah, Uthayasankar and Kamal, Muhammad Mustafa and Irani, Zahir and Weerakkody, Vishanth},
  title   = {Critical analysis of {Big Data} challenges and analytical methods},
  journal = {Journal of Business Research},
  volume  = {70},
  pages   = {263--286},
  year    = {2017},
  doi     = {10.1016/j.jbusres.2016.08.001}
}
@inproceedings{myalapalli2015high,
  author    = {Myalapalli, Vamsi Krishna and Totakura, Pradeep Raj Savarapu},
  title     = {High performance {PL/SQL} programming},
  booktitle = {Proc. IEEE Int. Conf. Pervasive Comput. (ICPC)},
  pages     = {1--6},
  year      = {2015},
  doi       = {10.1109/PERVASIVE.2015.7087114}
}
@inproceedings{sridhar2017big,
  author    = {Sridhar, K. T.},
  title     = {Big Data Analytics Using {SQL}: Quo Vadis?},
  booktitle = {Proc. CONFENIS},
  publisher = {Springer},
  pages     = {3--19},
  year      = {2017}
}
@article{nickerson2013method,
  author  = {Nickerson, Robert C. and Varshney, Upkar and Muntermann, Jan},
  title   = {A method for taxonomy development and its application in information systems},
  journal = {European Journal of Information Systems},
  volume  = {22},
  number  = {3},
  pages   = {336--359},
  year    = {2013},
  doi     = {10.1057/ejis.2012.26}
}
@inproceedings{duta2020compiling,
  author    = {Duta, Christian and Hirn, Denis and Grust, Torsten},
  title     = {Compiling {PL/SQL} Away: Lift-Off for Procedural Queries},
  booktitle = {Proc. Conf. Innovative Data Syst. Res. (CIDR)},
  year      = {2020}
}
@article{hevner2004design,
  author  = {Hevner, Alan R. and March, Salvatore T. and Park, Jinsoo and Ram, Sudha},
  title   = {Design science in information systems research},
  journal = {MIS Quarterly},
  volume  = {28},
  number  = {1},
  pages   = {75--105},
  year    = {2004}
}
""")

# 2) Verify zero missing citation keys between main.tex and references.bib
mtex_path = os.path.join(ROOT, "00_manuscript", "main.tex")
with open(mtex_path, "r", encoding="utf-8") as f:
    mtex = f.read()
with open(bib_path, "r", encoding="utf-8") as f:
    bib_txt = f.read()

cited_keys = set()
for m in re.findall(r"\\cite\{([^}]+)\}", mtex):
    for k in m.split(","):
        cited_keys.add(k.strip())
bib_keys = set(re.findall(r"@\w+\{([^,]+),", bib_txt))
missing = cited_keys - bib_keys
if missing:
    raise RuntimeError(f"Missing BibTeX keys in references.bib: {missing}")

# Refine exact Cloud-Dominant boundary statement in main.tex
mtex = mtex.replace(
    "On-Premise TCO breaks even against list-price GCP License-Included above $U^* = 61.7\\%$ monthly utilization (shifting to $82.9\\%$ at $\\delta=25\\%$ and $100.0\\%$ at $\\delta=50\\%$ committed-use discount) and against OCI License-Included at $U^* = 100.0\\%$, whereas BYOL cloud regimes remain cheaper across low-to-moderate batch duty cycles ($U^* = 100.0\\%$).",
    "On-Premise TCO ($\\$657.99$/month at full load) breaks even against list-price GCP License-Included above $U^* = 61.7\\%$ monthly utilization and shifts to $U^* = 82.9\\%$ under a $\\delta=25\\%$ committed-use discount, whereas deeply discounted GCP License-Included ($\\delta=50\\%$, $\\$526.80$/month at $U=100\\%$), OCI License-Included ($\\$646.65$/month at $U=100\\%$), and all BYOL cloud regimes remain strictly cloud-dominant across the entire $[0\\%, 100\\%]$ utilization spectrum."
)
with open(mtex_path, "w", encoding="utf-8", newline="\n") as f:
    f.write(mtex)

# 3) Overwrite Overleaf ZIP & Workspace ZIP + update SHA256-Manifest.txt
ov_zip = os.path.join(ROOT, "PLSQL-FINOPS-Overleaf-Q1.zip")
ms_dir = os.path.join(ROOT, "00_manuscript")
with zipfile.ZipFile(ov_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, _, fns in os.walk(ms_dir):
        for fn in sorted(fns):
            if fn != ".gitkeep":
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ms_dir).replace("\\", "/"))

ws_zip = os.path.join(ROOT, "PLSQL-FINOPS-Workspace.zip")
with zipfile.ZipFile(ws_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for dp, dns, fns in os.walk(ROOT):
        dns[:] = [d for d in sorted(dns) if d not in {".git", "__pycache__", ".venv"}]
        for fn in sorted(fns):
            if fn not in {"PLSQL-FINOPS-Workspace.zip", "SHA256-Manifest.txt"} and not fn.endswith((".aux",".bbl",".blg",".out")):
                fp = os.path.join(dp, fn)
                zf.write(fp, os.path.relpath(fp, ROOT).replace("\\", "/"))

def sha256_of(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for ch in iter(lambda: fh.read(65536), b""): h.update(ch)
    return h.hexdigest()

tracked = [
    "06_experiments_results/raw_logs/campaign_260runs_real.log",
    "06_experiments_results/raw_logs/campaign_7scales_910runs.log",
    "06_experiments_results/raw_logs/campaign_sensitivity_and_m5clean.log",
    "06_experiments_results/raw_logs/telemetry_260runs_verified.csv",
    "06_experiments_results/raw_logs/telemetry_1000runs_multiscale_v3.csv",
    "06_experiments_results/processed_csv/summary_260runs_stats.csv",
    "06_experiments_results/processed_csv/summary_7scales_and_sensitivity.csv",
    "05_advisor_cli/plsql_finops_advisor.py",
    "configs/finops_rate_cards.yaml",
    "WORKFLOW_CHECKLIST.md",
    "00_manuscript/main.tex",
    "00_manuscript/references.bib",
    "00_manuscript/tables/tab1_taxonomy_matrix.tex",
    "00_manuscript/tables/tab2_pilot_results.tex",
    "00_manuscript/tables/tab3_multiscale_3regime.tex",
    "00_manuscript/figures/fig1_plsql_finops_workflow.pdf",
    "00_manuscript/figures/fig2_pilot_finops_results.pdf",
    "00_manuscript/figures/fig3_multiscale_pareto.pdf",
    "PLSQL-FINOPS-Overleaf-Q1.zip",
    "PLSQL-FINOPS-Workspace.zip",
]
man_p = os.path.join(ROOT, "SHA256-Manifest.txt")
with open(man_p, "w", encoding="utf-8", newline="\n") as mf:
    mf.write("# PLSQL-FINOPS Zero-Estimation Cryptographic Audit Manifest (SHA-256)\n")
    mf.write("# Locked Venue: IEEE Transactions on Cloud Computing | Total Real Isolated Runs: 1,260\n")
    for rel in tracked:
        fp = os.path.join(ROOT, rel.replace("/", os.sep))
        if os.path.exists(fp):
            mf.write(f"{sha256_of(fp)}  {rel}\n")

print(f"[OK] Verified all {len(cited_keys)} citation keys in main.tex match references.bib (Zero missing keys).")
print(f"[OK] New references.bib SHA-256: {sha256_of(bib_path)}")
print(f"[OK] New Overleaf ZIP SHA-256  : {sha256_of(ov_zip)}")