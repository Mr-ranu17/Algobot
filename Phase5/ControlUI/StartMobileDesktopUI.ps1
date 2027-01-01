param(
    [string]$ConfigPath = "d:\algobot\Phase5\Config\control_ui_config.json",
    [switch]$EnsureFirewall
)

$ErrorActionPreference = "Stop"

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

$exampleCfg = "d:\algobot\Phase5\Config\control_ui_config.example.json"
if (-not (Test-Path $ConfigPath)) {
    Copy-Item -Path $exampleCfg -Destination $ConfigPath -Force
    Write-Output "Created default config at $ConfigPath (default PIN: 2026 -- change before remote use!)"
}

$cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json
$port = if ($cfg.port) { [int]$cfg.port } else { 8500 }

$pyExe = Find-RealPython
if (-not $pyExe) {
    Write-Error "Real Python 3 not found (Windows Store stub ignored). Install Python 3 with PATH enabled."
    exit 1
}

$ruleName = "XAUUSD AutoBot UI $port"
$null = netsh advfirewall firewall show rule name="$ruleName" 2>$null
if ($LASTEXITCODE -ne 0) {
    if ($EnsureFirewall) {
        $netshArgs = "advfirewall firewall add rule name=`"$ruleName`" dir=in action=allow protocol=TCP localport=$port profile=any"
        try { Start-Process -FilePath "netsh" -ArgumentList $netshArgs -Verb RunAs -Wait } catch {}
    } else {
        Write-Output "[TIP] Firewall rule '$ruleName' missing for Mobile/Tailscale. Re-run with -EnsureFirewall to add via Admin UAC."
    }
}

# Discover primary IPv4 LAN address for Mobile access on same Wi-Fi
$lanIp = "localhost"
try {
    $ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
           Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
           Select-Object -First 1 -ExpandProperty IPAddress
    if ($ips) { $lanIp = $ips }
} catch {}

Write-Output ""
Write-Output "=============================================================="
Write-Output "  XAUUSD PHASE 5B - UNIFIED MOBILE & DESKTOP CONTROL PANEL"
Write-Output "=============================================================="
Write-Output "  Python      : $pyExe"
Write-Output "  Desktop URL : http://127.0.0.1:$port"
Write-Output "  Mobile URL  : http://${lanIp}:$port  (Same Wi-Fi / Tailscale)"
Write-Output "  PIN         : See $ConfigPath (or set XAUUSD_UI_PIN env var)"
Write-Output "  Safety Lock : DEMO / PAPER ONLY (Real Money Locked in Phase 5)"
Write-Output "=============================================================="
Write-Output ""

& $pyExe "d:\algobot\Phase5\ControlUI\server.py" --config "$ConfigPath"
