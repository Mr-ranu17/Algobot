$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $here
$cfgPath = Join-Path $pkgRoot "ControlUI\control_ui_config.json"
$srvPath = Join-Path $pkgRoot "ControlUI\server.py"

if (-not (Test-Path $cfgPath)) {
    Write-Host "[INFO] First-time setup needed. Running Setup..." -ForegroundColor Yellow
    & (Join-Path $here "InstallUserDemo.ps1")
}

$cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
$port = if ($cfg.port) { $cfg.port } else { 8500 }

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
Write-Host "  Desktop App  : Opening standalone window (http://127.0.0.1:$port)"
Write-Host "  Mobile URL   : http://${lanIp}:$port  (Same Wi-Fi / Tailscale)"
Write-Host "  PIN          : $($cfg.pin)"
Write-Host "==============================================================" -ForegroundColor Cyan

# Start background HTTP server process
$pyArgs = "`"$srvPath`" --config `"$cfgPath`""
$srvProc = Start-Process -FilePath "python" -ArgumentList $pyArgs -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 1

# Open standalone App window in Edge or Chrome (--app hides browser URL bar)
$url = "http://127.0.0.1:$port"
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$chrome = "C:\Program Files\Google\Chrome\Application\chrome.exe"
if (Test-Path $chrome) {
    Start-Process -FilePath $chrome -ArgumentList "--app=$url"
} elseif (Test-Path $edge) {
    Start-Process -FilePath $edge -ArgumentList "--app=$url"
} else {
    Start-Process $url
}

Write-Host "App is running. Keep this window open (closing it stops remote UI; MT5 keeps running)."
try {
    Wait-Process -Id $srvProc.Id
} finally {
    if ($srvProc -and -not $srvProc.HasExited) { Stop-Process -Id $srvProc.Id -Force -ErrorAction SilentlyContinue }
}
