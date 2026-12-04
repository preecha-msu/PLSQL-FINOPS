import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np

fig, axes = plt.subplots(1, 3, figsize=(14.4, 4.5), dpi=300)
fig.patch.set_facecolor('white')

ax = axes[0]
m1_labels = ["Row-Loop", "Pipelined", "BULK 500", "BULK 25k", "BULK 5k"]
m1_elap = [12.37, 2.49, 1.31, 1.31, 1.20]
m1_colors = ["#64748B", "#0D9488", "#93C5FD", "#60A5FA", "#2563EB"]
bars = ax.bar(m1_labels, m1_elap, color=m1_colors, edgecolor="#1E293B", linewidth=0.9, width=0.56)
ax.set_title("(a) M1 ELT Latency & Sweet Spot (Cold)", fontsize=9.5, fontweight="bold", color="#0F172A", pad=8)
ax.set_ylabel("Median Elapsed Time (s)", fontsize=8.5, fontweight="bold", color="#1E293B")
ax.set_ylim(0, 14.8)
ax.grid(axis='y', linestyle='--', alpha=0.4, color='#94A3B8')
ax.tick_params(axis='x', labelsize=7.5, rotation=16)
for b, v in zip(bars, m1_elap):
    ax.text(b.get_x() + b.get_width()/2, v + 0.32, f"{v:.2f}s", ha="center", va="bottom", fontsize=7.4, fontweight="bold", color="#0F172A")
ax.annotate("10.3x Speedup\n(Sweet Spot)", xy=(4.0, 2.35), xytext=(2.85, 8.2),
            arrowprops=dict(arrowstyle="->", color="#2563EB", lw=1.2),
            fontsize=7.4, fontweight="bold", color="#1D4ED8", ha="center",
            bbox=dict(boxstyle="round,pad=0.28", fc="#EFF6FF", ec="#2563EB", lw=0.9))

ax2 = axes[1]
mods = ["M1\n(ELT)", "M2\n(Gravity)", "M3\n(JSON)", "M4\n(Gov.)", "M5\n(200k Par.)"]
base_cost = [0.02440, 0.00872, 0.02414, 0.00353, 0.00122]
plsql_cost = [0.00237, 0.00014, 0.00931, 0.00345, 0.00805]
x = np.arange(len(mods)); w = 0.34
ax2.bar(x - w/2, base_cost, w, label="Baseline", color="#94A3B8", edgecolor="#1E293B", linewidth=0.9)
b2 = ax2.bar(x + w/2, plsql_cost, w, label="PL/SQL Mechanism", color="#0D9488", edgecolor="#1E293B", linewidth=0.9)
b2[-1].set_facecolor("#F59E0B")
ax2.set_title("(b) GCP Unit Cost (USD / 1M Rows, Incl.)", fontsize=9.5, fontweight="bold", color="#0F172A", pad=8)
ax2.set_ylabel("Normalized Cost (USD / 1M Rows)", fontsize=8.5, fontweight="bold", color="#1E293B")
ax2.set_xticks(x); ax2.set_xticklabels(mods, fontsize=8); ax2.set_ylim(0, 0.0295)
ax2.grid(axis='y', linestyle='--', alpha=0.4, color='#94A3B8')
ax2.legend(fontsize=7.4, frameon=True, facecolor="#F8FAFC", edgecolor="#CBD5E1", loc="upper right")
ax2.text(0 + w/2 + 0.06, 0.0030, "-90.3%", ha="center", va="bottom", fontsize=7.0, fontweight="bold", color="#0F766E")
ax2.annotate("-98.4%\n(No Egress)", xy=(1 + w/2, 0.0004), xytext=(1.28, 0.0125),
             arrowprops=dict(arrowstyle="->", color="#0D9488", lw=1.0), ha="center", fontsize=7.0, fontweight="bold", color="#0F766E",
             bbox=dict(boxstyle="round,pad=0.2", fc="#F0FDFA", ec="#0D9488", lw=0.8))
ax2.text(2 + w/2 + 0.07, 0.0099, "-61.4%", ha="center", va="bottom", fontsize=7.0, fontweight="bold", color="#0F766E")
ax2.text(3 + w/2 + 0.05, 0.0041, "-2.3%", ha="center", va="bottom", fontsize=6.9, fontweight="bold", color="#0F766E")
ax2.annotate("Job Spawn\nOverhead\n(+5.6x)", xy=(4 + w/2, 0.0084), xytext=(3.88, 0.0162),
             arrowprops=dict(arrowstyle="->", color="#D97706", lw=1.1), ha="center", fontsize=6.9, fontweight="bold", color="#B45309",
             bbox=dict(boxstyle="round,pad=0.22", fc="#FFFBEB", ec="#D97706", lw=0.9))

ax3 = axes[2]
rmods = ["M1\n(BULK 5k)", "M1\n(Pipelined)", "M3\n(Ext JSON)", "M4\n(ERRLOG)"]
r_base = [54.97, 54.97, 28.57, 49.33]; r_opt = [7.91, 0.07, 0.00, 30.17]
xr = np.arange(len(rmods))
ax3.bar(xr - w/2, r_base, w, label="Baseline Redo", color="#CBD5E1", edgecolor="#1E293B", linewidth=0.9)
ax3.bar(xr + w/2, r_opt, w, label="PL/SQL Redo", color="#2563EB", edgecolor="#1E293B", linewidth=0.9)
ax3.set_title("(c) Redo I/O Footprint (MB / Pilot Batch)", fontsize=9.5, fontweight="bold", color="#0F172A", pad=8)
ax3.set_ylabel("Redo Generated (MB)", fontsize=8.5, fontweight="bold", color="#1E293B")
ax3.set_xticks(xr); ax3.set_xticklabels(rmods, fontsize=7.8); ax3.set_ylim(0, 65)
ax3.grid(axis='y', linestyle='--', alpha=0.4, color='#94A3B8')
ax3.legend(fontsize=7.4, frameon=True, facecolor="#F8FAFC", edgecolor="#CBD5E1", loc="upper right")
for idx, (rb, ro) in enumerate(zip(r_base, r_opt)):
    ax3.text(idx + w/2 + 0.04, ro + 1.4, f"-{(rb - ro)/rb*100.0:.1f}%", ha="center", va="bottom", fontsize=7.0, fontweight="bold", color="#1D4ED8")

plt.tight_layout(pad=0.8)
plt.savefig("00_manuscript/figures/fig2_pilot_finops_results.pdf", format="pdf", bbox_inches="tight")
plt.savefig("06_experiments_results/figures_pdf/fig2_pilot_finops_results.pdf", format="pdf", bbox_inches="tight")
print("[OK] Saved Vector PDF Figure 2 -> 00_manuscript/figures/fig2_pilot_finops_results.pdf")