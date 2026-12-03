import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

fig, ax = plt.subplots(figsize=(14, 7.8), dpi=300)
ax.set_xlim(0, 100); ax.set_ylim(0, 100); ax.axis('off'); fig.patch.set_facecolor('white')
def box(x, y, w, h, fc='#FFFFFF', ec='#64748B', lw=1.3, ls='-'):
    ax.add_patch(FancyBboxPatch((x+0.3, y+0.3), w-0.6, h-0.6, boxstyle="round,pad=0.3,rounding_size=0.8", facecolor=fc, edgecolor=ec, lw=lw, ls=ls))

ax.text(50, 96.8, "PLSQL-FINOPS: Two-Dimensional Taxonomy & Empirical On-Premise vs. Google Cloud Workflow", ha='center', va='center', fontsize=12, fontweight='bold', color='#0F172A')
for y, t in [(82,"PHASE 1:\nWORKLOAD &\nDATA LAYER"),(65.5,"PHASE 2:\nPARITY GATE"),(43.5,"PHASE 3:\nPL/SQL TAXONOMY\nENGINE (M1-M5)"),(14.5,"PHASE 4:\nGCP / ON-PREM\n& FINOPS")]:
    ax.text(7.5, y, t, ha='center', va='center', fontsize=8.5, fontweight='bold', color='#1E293B')
box(15.5, 71, 64, 22, '#F8FAFC', '#64748B'); ax.text(47.5, 90, "SYNTHETIC BIG DATA WORKLOAD & BENCHMARK PIPELINE (1M-100M Rows | 1-100 GB)", ha='center', fontsize=8.8, fontweight='bold')
for i, (t, s) in enumerate([("TPC-DI / TPC-H","Fact Tables"),("Uniform vs. Zipfian","80/20 Skew"),("Nested JSON","5-50 GB on GCS"),("Dirty & PII Data","5-15% Injection")]):
    cx = 16.8 + i*15.7; box(cx, 74, 14.8, 13, '#FFFFFF', '#64748B'); ax.text(cx+7.4, 82, t, ha='center', fontsize=7.8, fontweight='bold'); ax.text(cx+7.4, 77, s, ha='center', fontsize=7)
box(15.5, 62.5, 64, 5.8, '#E2E8F0', '#1E293B', 1.5); ax.text(47.5, 65.4, "UNBIASED PARITY GATE: Cold/Warm Cache Flush, 60% CPU Cap & Locked vCPU/RAM/SSD", ha='center', fontsize=8, fontweight='bold')
for i, (mt, mm, fc, ec, ls) in enumerate([("M1: Batch ELT","BULK COLLECT\n& FORALL",'#FFFFFF','#64748B','--'),("M2: Data Gravity","In-DB Filter\nvs. GCP Egress",'#EFF6FF','#2563EB','-'),("M3: Hybrid JSON","GCS External\n& JSON_TABLE",'#CCFBF1','#0D9488','-'),("M4: Governance","DBMS_ERRLOG\n& Redaction",'#EFF6FF','#2563EB','-'),("M5: Parallelism","PARALLEL\n_EXECUTE",'#FFFFFF','#64748B','--')]):
    mx = 16.2 + i*12.7; box(mx, 30, 11.9, 28, fc, ec, 1.5, ls); ax.text(mx+5.95, 54, mt, ha='center', fontsize=7.6, fontweight='bold'); ax.text(mx+5.95, 42, mm, ha='center', fontsize=7.2)
box(15.5, 3.5, 64, 22, '#E6FFFA', '#0D9488', 1.5); ax.text(47.5, 22.2, "ON-PREMISE VS. GOOGLE CLOUD TESTBED & 3-REGIME FINOPS MODEL", ha='center', fontsize=8.8, fontweight='bold')
for i, (nt, ns) in enumerate([("On-Premise","Fixed vCPU / NVMe"),("Google Cloud","GCE + SSD + GCS"),("CapEx Model","C_On-Prem (5-Yr)"),("3-Regime FinOps","GCP / OCI / BYOL")]):
    nx = 16.8 + i*15.7; box(nx, 5.5, 14.8, 14, '#FFFFFF', '#0D9488'); ax.text(nx+7.4, 15, nt, ha='center', fontsize=7.8, fontweight='bold', color='#0F766E'); ax.text(nx+7.4, 9.5, ns, ha='center', fontsize=7)
box(81.2, 3.5, 17.6, 89.5, '#F8FAFC', '#64748B'); ax.text(90, 89, "GRANT & FINOPS\nAUDIT", ha='center', fontsize=8.4, fontweight='bold')
box(82.3, 16, 15.4, 69, '#FFFBEB', '#D97706', 1.5); ax.text(90, 50, "V$MYSTAT Telemetry\n\nUSD / 1M Rows\nUSD / GB\n\nBYOL vs. Included\n\n10-Run Median\nWilcoxon p < 0.05\n\nAdvisor CLI", ha='center', va='center', fontsize=7.3, fontweight='bold', color='#92400E')
box(82.3, 5, 15.4, 9, '#FFFFFF', '#64748B'); ax.text(90, 9.5, "Overleaf ZIP &\nGitHub SHA-256", ha='center', va='center', fontsize=7.2, fontweight='bold')
plt.savefig("00_manuscript/figures/fig1_plsql_finops_workflow.pdf", format="pdf", bbox_inches="tight")