param([string]$CustomPin = "")

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $here

Write-Host ""
Write-Host "=== XAUUSD Phase 5 Demo Bot - Private User Setup ===" -ForegroundColor Cyan

# Check Python 3
$pyCmd = Get-Command python -ErrorAction SilentlyContinue
if (-not $pyCmd) {
    Write-Host "[ERROR] Python 3 is required to run the Control App UI. Install from python.org (free) and re-run." -ForegroundColor Red
    pause
    exit 1
}

# Find local MT5 Terminal Data Directory
$metaQuotesRoot = Join-Path $env:APPDATA "MetaQuotes\Terminal"
if (-not (Test-Path $metaQuotesRoot)) {
    Write-Host "[ERROR] MetaTrader 5 data folder not found at $metaQuotesRoot. Open MT5 once first." -ForegroundColor Red
    pause
    exit 1
}

$terminals = Get-ChildItem -Path $metaQuotesRoot -Directory | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Experts") }
if ($terminals.Count -eq 0) {
    Write-Host "[ERROR] No initialized MT5 MQL5\Experts folder found. Open MT5 once first." -ForegroundColor Red
    pause
    exit 1
}

$targetTerm = $terminals[0]
if ($terminals.Count -gt 1) {
    Write-Host "Multiple MT5 terminals detected; using most recently active:" -ForegroundColor Yellow
    $targetTerm = $terminals | Sort-Object LastWriteTime -Descending | Select-Object -First 1
}
Write-Host "Using MT5 Terminal: $($targetTerm.FullName)" -ForegroundColor Green

$expDest = Join-Path $targetTerm.FullName "MQL5\Experts\XAUUSD_DemoApp"
$preDest = Join-Path $targetTerm.FullName "MQL5\Presets\Phase5"
$tstDest = Join-Path $targetTerm.FullName "MQL5\Profiles\Tester"
$ctrlDir = Join-Path $targetTerm.FullName "MQL5\Files\XAUUSD_Phase5\Control"
New-Item -ItemType Directory -Force -Path $expDest, $preDest, $tstDest, $ctrlDir | Out-Null

Copy-Item -Path (Join-Path $pkgRoot "MT5_Experts\*.ex5") -Destination $expDest -Force
Copy-Item -Path (Join-Path $pkgRoot "MT5_Presets\*.set") -Destination $preDest -Force
Copy-Item -Path (Join-Path $pkgRoot "MT5_Presets\*.set") -Destination $tstDest -Force

if ([string]::IsNullOrWhiteSpace($CustomPin)) {
    $entered = Read-Host "Set your Control App PIN (press Enter for default 2026)"
    $CustomPin = if ([string]::IsNullOrWhiteSpace($entered)) { "2026" } else { $entered.Trim() }
}

$auditPath = Join-Path $pkgRoot "control_audit.csv"
$cfgObj = [ordered]@{
    host          = "0.0.0.0"
    port          = 8500
    pin           = $CustomPin
    mt5_files_dir = $ctrlDir
    audit_log_csv = $auditPath
    lot_min       = 0.01
    lot_max       = 0.10
    rr_min        = 0.25
    rr_max        = 5.00
}
$cfgPath = Join-Path $pkgRoot "ControlUI\control_ui_config.json"
$cfgObj | ConvertTo-Json -Depth 3 | Set-Content -Path $cfgPath -Encoding UTF8

Write-Host ""
Write-Host "[SUCCESS] Installed compiled Demo EAs (.ex5) and local Private Config!" -ForegroundColor Green
Write-Host "Next Steps in MT5:"
Write-Host "  1. Log into a DEMO Hedge account in MT5 (Real-money orders remain safety-locked)."
Write-Host "  2. Open two XAUUSD M5 charts:"
Write-Host "     - Attach Experts\XAUUSD_DemoApp\XAUUSD_EMA50_Phase5EA (Load Phase5\EMA50_Phase5_Demo.set)"
Write-Host "     - Attach Experts\XAUUSD_DemoApp\XAUUSD_VWAP9EMA_Phase5EA (Load Phase5\VWAP9EMA_Phase5_Demo.set)"
Write-Host "  3. Enable MT5 Algo Trading, then double-click Start_XAUUSD_Bot_App.bat!"
Write-Host ""
