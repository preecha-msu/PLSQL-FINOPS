$ErrorActionPreference = "Stop"
$Root = "E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2"
Set-Location -Path $Root

Write-Host "==> [1/3] Generating Expanded 8-Section Manuscript, Figures 1-5, Tables 1-7 & Overleaf ZIP..." -ForegroundColor Cyan
python "E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\_local_archive\build_q1_manuscript_engine.py"
if ($LASTEXITCODE -ne 0) { throw "Python manuscript engine failed with exit code $LASTEXITCODE" }

Write-Host "==> [2/3] Compiling Standalone PDF & Auditing Float/Reference Page Order..." -ForegroundColor Cyan
$MsDir  = Join-Path $Root "00_manuscript"
$OutPdf = Join-Path $Root "PLSQL-FINOPS-IEEE-TCC-Manuscript.pdf"
$TectonicExe = Join-Path $Root "_local_archive\bin\tectonic.exe"

Push-Location $MsDir
try {
    & $TectonicExe --keep-intermediates main.tex
    if ($LASTEXITCODE -ne 0) { throw "Tectonic LaTeX compilation failed with exit code $LASTEXITCODE" }
    Copy-Item (Join-Path $MsDir "main.pdf") $OutPdf -Force
    python "E:\TeachPree\Research_Academic_Services\PLSQL-FINOPS-V2\_local_archive\verify_pdf_layout.py"
} finally {
    Remove-Item (Join-Path $MsDir "main.pdf"), (Join-Path $MsDir "*.aux"), (Join-Path $MsDir "*.bbl"), (Join-Path $MsDir "*.blg"), (Join-Path $MsDir "*.log"), (Join-Path $MsDir "*.out") -Force -ErrorAction SilentlyContinue
    Pop-Location
}

Write-Host "`n==> [3/3] ALL OUTPUTS VERIFIED & UPDATED!" -ForegroundColor Green
Get-Item (Join-Path $Root "PLSQL-FINOPS-Overleaf-Q1.zip"), $OutPdf | Select-Object Name, @{N="Size_KB";E={[math]::Round($_.Length/1KB,1)}}, LastWriteTime
