import os, re, shutil, subprocess, importlib.util as iu
from pathlib import Path

BASE = Path(r"E:\TeachPree\Research_Academic_Services")
V2   = BASE / "PLSQL-FINOPS-V2"

def has_pkg(name: str) -> bool:
    try:
        return iu.find_spec(name) is not None
    except (ImportError, ModuleNotFoundError, ValueError):
        return False

print("=== [1/4] Python Packages Audit ===")
pkgs = ["oracledb", "duckdb", "psycopg", "psycopg2", "pymysql", "mysql.connector", "scipy", "matplotlib", "pandas", "pyarrow"]
for k in pkgs:
    print(f"  {k:<18}: {has_pkg(k)}")

print("\n=== [2/4] Windows DB/Container Services & Winget Audit ===")
ps_cmd = (
    "Get-Service | Where-Object { $_.Name -match 'Oracle|postgres|mysql|mariadb|docker' "
    "-or $_.DisplayName -match 'Oracle|PostgreSQL|MySQL|Docker' } | "
    "Select-Object Status, Name, DisplayName | Format-Table -AutoSize | Out-String -Width 160"
)
svc = subprocess.run(["powershell", "-NoProfile", "-Command", ps_cmd], capture_output=True, text=True)
print(svc.stdout.strip() or "  (No matching services found)")
print("  winget path       :", shutil.which("winget"))
print("  docker path       :", shutil.which("docker"))

print("\n=== [3/4] Searching Existing Binaries (psql, mysql, tectonic) ===")
search_roots = [
    V2,
    Path(r"C:\Program Files\PostgreSQL"),
    Path(r"C:\Program Files\MySQL"),
    Path(r"D:\PostgreSQL"),
    Path(r"D:\MySQL"),
    Path.home() / "AppData/Local",
]
for r in search_roots:
    if not r.exists():
        continue
    for pat in ("tectonic.exe", "psql.exe", "mysqld.exe", "mysql.exe"):
        try:
            for hit in r.rglob(pat):
                print(f"  [BIN] {pat:<14} -> {hit}")
                break
        except PermissionError:
            pass

ps1_build = V2 / "build_q1_manuscript_and_pdf.ps1"
if ps1_build.exists():
    for ln in ps1_build.read_text(encoding="utf-8", errors="ignore").splitlines():
        if "tectonic" in ln.lower():
            print("  [BUILD_PS1]       ->", ln.strip())

print("\n=== [4/4] Git Remotes & CASCADE-SQL Discovery ===")
for d in sorted(p for p in BASE.iterdir() if p.is_dir()):
    if "cascade" in d.name.lower() or (d / ".git").exists():
        rem = subprocess.run(["git", "-C", str(d), "remote", "-v"], capture_output=True, text=True)
        out = rem.stdout.strip().splitlines()
        print(f"  [DIR] {d.name:<24} -> {out[0] if out else '(no git remote)'}")

ls_rem = subprocess.run(["git", "ls-remote", "https://github.com/preecha-msu/CASCADE-SQL.git", "HEAD"], capture_output=True, text=True)
print("  [REMOTE CHECK] https://github.com/preecha-msu/CASCADE-SQL.git ->",
      "ACCESSIBLE (" + ls_rem.stdout.split()[0][:12] + ")" if ls_rem.returncode == 0 and ls_rem.stdout else f"RC={ls_rem.returncode} {ls_rem.stderr.strip()[:80]}")