param(
    [string]$Mt5DataDir = "C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075",
    [string]$Phase5Root = "d:\algobot\Phase5",
    [string]$OutDistDir = "d:\algobot\Phase5\Dist"
)

$ErrorActionPreference = "Stop"

$pkgName   = "XAUUSD_Phase5_UserDemoApp"
$finalDir  = Join-Path $OutDistDir $pkgName
$stageDir  = Join-Path $env:TEMP ("XAUUSD_P5_Stage_" + $PID)
$zipPath   = Join-Path $OutDistDir ($pkgName + ".zip")

if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
if (Test-Path $zipPath)  { Remove-Item $zipPath -Force }

$dirExperts = Join-Path $stageDir "MT5_Experts"
$dirPresets = Join-Path $stageDir "MT5_Presets"
$dirUI      = Join-Path $stageDir "ControlUI"
$dirStatic  = Join-Path $dirUI "static"
$dirScripts = Join-Path $stageDir "Scripts"
New-Item -ItemType Directory -Force -Path $dirExperts, $dirPresets, $dirStatic, $dirScripts | Out-Null

# 1. Copy compiled .ex5 ONLY (never leak .mq5/.mqh source files to end-user package)
$ex5Files = @(
    (Join-Path $Mt5DataDir "MQL5\Experts\Phase5\Experts\XAUUSD_EMA50_Phase5EA.ex5"),
    (Join-Path $Mt5DataDir "MQL5\Experts\Phase5\Experts\XAUUSD_VWAP9EMA_Phase5EA.ex5")
)
foreach ($f in $ex5Files) {
    if (-not (Test-Path $f)) {
        throw "Compiled .ex5 missing: $f (compile Phase5 EAs via MetaEditor64 first)"
    }
    Copy-Item -Path $f -Destination $dirExperts -Force
}

# 2. Copy verified Demo .set presets
Copy-Item -Path (Join-Path $Phase5Root "Config\EMA50_Phase5_Demo.set") -Destination $dirPresets -Force
Copy-Item -Path (Join-Path $Phase5Root "Config\VWAP9EMA_Phase5_Demo.set") -Destination $dirPresets -Force

# 3. Copy standalone ControlUI runtime (zero external dependencies)
Copy-Item -Path (Join-Path $Phase5Root "ControlUI\server.py") -Destination $dirUI -Force
Copy-Item -Path (Join-Path $Phase5Root "ControlUI\static\index.html") -Destination $dirStatic -Force

# 4. Generate end-user Installer script (auto-detects user's own MT5 Data Folder -> 100% local privacy)
$installPs1 = @'
param([string]$CustomPin = "")

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $here

function Find-RealPython {
    $candidates = @()
    foreach ($cmdName in @("python", "python3", "py")) {
        $cmds = Get-Command $cmdName -All -ErrorAction SilentlyContinue
        foreach ($c in $cmds) {
            if ($c.Source -and ($c.Source -notmatch '\\WindowsApps\\')) {
                $candidates += $c.Source
            }
        }
    }
    foreach ($pattern in @(
        "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
        "C:\Python3*\python.exe",
        "$env:ProgramFiles\Python3*\python.exe"
    )) {
        Get-Item $pattern -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object {
            $candidates += $_.FullName
        }
    }
    foreach ($exe in ($candidates | Select-Object -Unique)) {
        try {
            $ver = & $exe -c "import sys; print(sys.version_info[0])" 2>$null
            if ($LASTEXITCODE -eq 0 -and ($ver -match '^3')) { return $exe }
        } catch {}
    }
    return $null
}

function Ensure-FirewallRule([int]$Port) {
    $ruleName = "XAUUSD AutoBot UI $Port"
    $exists = netsh advfirewall firewall show rule name="$ruleName" 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] Windows Firewall rule '$ruleName' already active." -ForegroundColor Green
        return
    }
    Write-Host "Configuring Windows Firewall for Mobile/Tailscale access on TCP port $Port..." -ForegroundColor Yellow
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $netshArgs = "advfirewall firewall add rule name=`"$ruleName`" dir=in action=allow protocol=TCP localport=$Port profile=any"
    try {
        if ($isAdmin) {
            Start-Process -FilePath "netsh" -ArgumentList $netshArgs -Wait -NoNewWindow
        } else {
            Write-Host "Approve the Windows Admin UAC prompt to allow Mobile/Tailscale connection on port $Port..." -ForegroundColor Cyan
            Start-Process -FilePath "netsh" -ArgumentList $netshArgs -Verb RunAs -Wait
        }
        $verify = netsh advfirewall firewall show rule name="$ruleName" 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] Windows Firewall rule '$ruleName' added cleanly!" -ForegroundColor Green
        } else {
            Write-Host "[WARN] Firewall rule not added. Local PC (127.0.0.1) still works; run Setup_Demo_Bot.bat as Admin if Mobile needs access." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "[WARN] UAC skipped or denied. Local PC works; for Mobile access run in Admin PowerShell: netsh $netshArgs" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "=== XAUUSD Phase 5 Demo Bot - Private User Setup ===" -ForegroundColor Cyan

# Check real Python 3 (ignoring Windows Store dummy alias)
$pyExe = Find-RealPython
if (-not $pyExe) {
    Write-Host "[ERROR] Real Python 3 not found (Windows Store stub ignored)." -ForegroundColor Red
    Write-Host "Download free Python 3 from https://www.python.org/downloads/ (tick 'Add python.exe to PATH') and re-run Setup." -ForegroundColor Yellow
    pause
    exit 1
}
Write-Host "Using Python: $pyExe" -ForegroundColor Green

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

Ensure-FirewallRule 8500

Write-Host ""
Write-Host "[SUCCESS] Installed compiled Demo EAs (.ex5) and local Private Config!" -ForegroundColor Green
Write-Host "Next Steps in MT5:"
Write-Host "  1. Log into a DEMO Hedge account in MT5 (Real-money orders remain safety-locked)."
Write-Host "  2. Open two XAUUSD M5 charts:"
Write-Host "     - Attach Experts\XAUUSD_DemoApp\XAUUSD_EMA50_Phase5EA (Load Phase5\EMA50_Phase5_Demo.set)"
Write-Host "     - Attach Experts\XAUUSD_DemoApp\XAUUSD_VWAP9EMA_Phase5EA (Load Phase5\VWAP9EMA_Phase5_Demo.set)"
Write-Host "  3. Enable MT5 Algo Trading, then double-click Start_XAUUSD_Bot_App.bat!"
Write-Host ""
'@
$installPs1 | Set-Content -Path (Join-Path $dirScripts "InstallUserDemo.ps1") -Encoding UTF8

$setupBat = @'
@echo off
powershell -ExecutionPolicy Bypass -File "%~dp0Scripts\InstallUserDemo.ps1"
pause
'@
$setupBat | Set-Content -Path (Join-Path $stageDir "Setup_Demo_Bot.bat") -Encoding ASCII

# 5. Generate 1-Click App Launcher (opens Chrome/Edge in standalone --app window + prints Mobile Wi-Fi URL)
$launchPs1 = @'
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $here
$cfgPath = Join-Path $pkgRoot "ControlUI\control_ui_config.json"
$srvPath = Join-Path $pkgRoot "ControlUI\server.py"
$outLog  = Join-Path $pkgRoot "ControlUI\server.log"
$errLog  = Join-Path $pkgRoot "ControlUI\server.err.log"

function Find-RealPython {
    $candidates = @()
    foreach ($cmdName in @("python", "python3", "py")) {
        $cmds = Get-Command $cmdName -All -ErrorAction SilentlyContinue
        foreach ($c in $cmds) {
            if ($c.Source -and ($c.Source -notmatch '\\WindowsApps\\')) {
                $candidates += $c.Source
            }
        }
    }
    foreach ($pattern in @(
        "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
        "C:\Python3*\python.exe",
        "$env:ProgramFiles\Python3*\python.exe"
    )) {
        Get-Item $pattern -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object {
            $candidates += $_.FullName
        }
    }
    foreach ($exe in ($candidates | Select-Object -Unique)) {
        try {
            $ver = & $exe -c "import sys; print(sys.version_info[0])" 2>$null
            if ($LASTEXITCODE -eq 0 -and ($ver -match '^3')) { return $exe }
        } catch {}
    }
    return $null
}

function Test-LocalPortReady([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne(350, $false)) { return $false }
        $client.EndConnect($iar)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Open-AppWindow([string]$Url) {
    $edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
    $chrome = "C:\Program Files\Google\Chrome\Application\chrome.exe"
    if (Test-Path $chrome) {
        Start-Process -FilePath $chrome -ArgumentList "--app=$Url"
    } elseif (Test-Path $edge) {
        Start-Process -FilePath $edge -ArgumentList "--app=$Url"
    } else {
        Start-Process $Url
    }
}

if (-not (Test-Path $cfgPath)) {
    Write-Host "[INFO] First-time setup needed. Running Setup..." -ForegroundColor Yellow
    & (Join-Path $here "InstallUserDemo.ps1")
}

$cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
$port = if ($cfg.port) { [int]$cfg.port } else { 8500 }

# Start MT5 Desktop automatically if installed & not running
$mt5Proc = Get-Process terminal64 -ErrorAction SilentlyContinue
if (-not $mt5Proc) {
    $mt5Exe = "C:\Program Files\MetaTrader 5\terminal64.exe"
    if (Test-Path $mt5Exe) {
        Start-Process -FilePath $mt5Exe
        Write-Host "Launched MetaTrader 5..." -ForegroundColor Green
    }
}

$lanIp = "localhost"
try {
    $ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
           Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
           Select-Object -First 1 -ExpandProperty IPAddress
    if ($ips) { $lanIp = $ips }
} catch {}

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host "  XAUUSD AUTOBOT APP (100% PRIVATE ON YOUR DEVICE)" -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host "  Desktop App  : http://127.0.0.1:$port"
Write-Host "  Mobile URL   : http://${lanIp}:$port  (Same Wi-Fi / Tailscale)"
Write-Host "  PIN          : $($cfg.pin)"
Write-Host "==============================================================" -ForegroundColor Cyan

# If server is already listening on $port, open window without duplicate spawn
if (Test-LocalPortReady $port) {
    Write-Host "[READY] Control server already active on port $port. Opening App window..." -ForegroundColor Green
    Open-AppWindow "http://127.0.0.1:$port"
    exit 0
}

$pyExe = Find-RealPython
if (-not $pyExe) {
    Write-Host "[ERROR] Real Python 3 not found on this PC (Windows Store stub ignored)." -ForegroundColor Red
    Write-Host "Install Python 3 from https://www.python.org/downloads/ (tick 'Add python.exe to PATH') and retry." -ForegroundColor Yellow
    pause
    exit 1
}

$ruleCheck = netsh advfirewall firewall show rule name="XAUUSD AutoBot UI $port" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "[TIP] Firewall rule 'XAUUSD AutoBot UI $port' not found. Run Setup_Demo_Bot.bat once if Mobile cannot connect." -ForegroundColor Yellow
}

# Start background HTTP server with log capture and verify port is accepting before opening browser
$pyArgs = "`"$srvPath`" --config `"$cfgPath`""
$srvProc = Start-Process -FilePath $pyExe -ArgumentList $pyArgs -PassThru -WindowStyle Hidden -RedirectStandardOutput $outLog -RedirectStandardError $errLog

$ready = $false
for ($i = 0; $i -lt 25; $i++) {
    if ($srvProc.HasExited) { break }
    if (Test-LocalPortReady $port) { $ready = $true; break }
    Start-Sleep -Milliseconds 400
}

if (-not $ready) {
    Write-Host "[ERROR] Control server failed to listen on 127.0.0.1:$port." -ForegroundColor Red
    if (Test-Path $errLog) {
        $errTxt = Get-Content $errLog -Raw -ErrorAction SilentlyContinue
        if ($errTxt) { Write-Host $errTxt -ForegroundColor Yellow }
    }
    if (Test-Path $outLog) {
        $outTxt = Get-Content $outLog -Raw -ErrorAction SilentlyContinue
        if ($outTxt) { Write-Host $outTxt -ForegroundColor Gray }
    }
    pause
    exit 1
}

Write-Host "[READY] Server listening on http://127.0.0.1:$port ($pyExe)" -ForegroundColor Green
Open-AppWindow "http://127.0.0.1:$port"

Write-Host "App is running. Keep this window open (closing it stops remote UI; MT5 keeps running)."
try {
    Wait-Process -Id $srvProc.Id
} finally {
    if ($srvProc -and -not $srvProc.HasExited) { Stop-Process -Id $srvProc.Id -Force -ErrorAction SilentlyContinue }
}
'@
$launchPs1 | Set-Content -Path (Join-Path $dirScripts "LaunchUserApp.ps1") -Encoding UTF8

$startBat = @'
@echo off
powershell -ExecutionPolicy Bypass -File "%~dp0Scripts\LaunchUserApp.ps1"
'@
$startBat | Set-Content -Path (Join-Path $stageDir "Start_XAUUSD_Bot_App.bat") -Encoding ASCII

# 6. Plain-English User Quickstart
$quickTxt = @'
XAUUSD PHASE 5 DEMO AUTOBOT - USER QUICKSTART (100% PRIVATE ON YOUR DEVICE)
===========================================================================

PRIVACY GUARANTEE:
- Runs 100% locally on your own Windows PC / VPS and your own MT5 Demo account.
- Zero developer cloud servers: nobody else can see your balance, trades, or PIN.
- Demo Safety Lock active: Real-money accounts remain blocked in Phase 5.

FIRST-TIME SETUP (DO ONCE):
1. Double-click Setup_Demo_Bot.bat (select your PIN, default 2026).
2. Open MetaTrader 5 logged into your DEMO Hedge account:
   - Open two XAUUSD M5 charts.
   - Chart 1: Drag Experts -> XAUUSD_DemoApp -> XAUUSD_EMA50_Phase5EA (Load EMA50_Phase5_Demo.set).
   - Chart 2: Drag Experts -> XAUUSD_DemoApp -> XAUUSD_VWAP9EMA_Phase5EA (Load VWAP9EMA_Phase5_Demo.set).
   - Turn MT5 toolbar "Algo Trading" button ON (Green).
   (MT5 remembers attached charts across restarts.)

DAILY AUTO-TRADING & MOBILE / DESKTOP APP:
1. Double-click Start_XAUUSD_Bot_App.bat
   - Opens a clean standalone Desktop App window automatically.
   - Shows Mobile URL (http://<Your-WiFi-IP>:8500) to open in Android/iPhone browser.
   - On Phone Chrome/Safari: tap "Add to Home Screen" for a mobile app icon.
2. Inside the App:
   - Use ON/OFF switch buttons to run EMA50 & VWAP independently or Combined.
   - Tap any of the 4 Mode Cards (London Off Normal, London Liquidity Only, Hybrid, Overlap VWAP).
   - Adjust Lot Size and R:R freely with - / + steppers and click "Apply Lot & R:R".
3. Free Outside-WiFi Mobile Access (Rs.0):
   - Install free Tailscale on PC and Mobile and open http://<Tailscale-IP>:8500.
   - Enter your MT5 Mobile MetaQuotes ID inside MT5 Desktop (Tools -> Options -> Notifications)
     to receive instant trade push alerts on your phone.
'@
$quickTxt | Set-Content -Path (Join-Path $stageDir "USER_QUICKSTART.txt") -Encoding UTF8

# 7. Compress clean stage to distributable Zip and mirror to Dist folder
New-Item -ItemType Directory -Force -Path $OutDistDir, $finalDir | Out-Null
Compress-Archive -Path "$stageDir\*" -DestinationPath $zipPath -Force
Get-ChildItem $stageDir -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($stageDir.Length).TrimStart('\')
    $dst = Join-Path $finalDir $rel
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    Copy-Item -Path $_.FullName -Destination $dst -Force
}
Remove-Item $stageDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Output "USER_DEMO_PACKAGE_DIR=$finalDir"
Write-Output "USER_DEMO_PACKAGE_ZIP=$zipPath"
Get-ChildItem $finalDir -Recurse -File | ForEach-Object { "  PACKAGED: $($_.FullName.Substring($finalDir.Length + 1)) ($($_.Length) bytes)" }
