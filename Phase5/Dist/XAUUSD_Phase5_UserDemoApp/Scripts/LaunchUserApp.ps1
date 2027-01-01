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
