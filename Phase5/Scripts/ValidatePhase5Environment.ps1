param(
    [string]$TerminalDataDir = "C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075",
    [string]$OutputJson = "d:\algobot\Phase5\Reports\Final\phase5_environment.json",
    [string]$OutputMd   = "d:\algobot\Phase5\Reports\Final\PHASE5_ENVIRONMENT_CHECKLIST.md"
)

$ErrorActionPreference = "Stop"

# Ensure output directory exists
New-Item -ItemType Directory -Force -Path (Split-Path $OutputJson) | Out-Null

# Local / UTC Time & DST Check
$nowLocal = [DateTime]::Now
$nowUtc   = [DateTime]::UtcNow
$localTz  = [System.TimeZoneInfo]::Local
$utcOffsetHours = [Math]::Round(($nowLocal - $nowUtc).TotalHours, 2)

# London / EET TZ DST calculation
$londonTz = $null
$eetTz    = $null
try { $londonTz = [System.TimeZoneInfo]::FindSystemTimeZoneById("GMT Standard Time") } catch {}
try { $eetTz    = [System.TimeZoneInfo]::FindSystemTimeZoneById("FLE Standard Time") } catch {}

$londonOffset = if ($londonTz) { $londonTz.GetUtcOffset($nowUtc).TotalHours } else { $null }
$eetOffset    = if ($eetTz)    { $eetTz.GetUtcOffset($nowUtc).TotalHours }    else { $null }
$londonDst    = if ($londonTz) { $londonTz.IsDaylightSavingTime($nowUtc) }    else { $null }
$eetDst       = if ($eetTz)    { $eetTz.IsDaylightSavingTime($nowUtc) }       else { $null }

# Read MT5 common.ini safely (masking exact login in public markdown while logging presence locally)
$commonIniPath = Join-Path $TerminalDataDir "config\common.ini"
$brokerServer = "UNKNOWN"
$algoEnabled  = "UNKNOWN"
$loginPresent = $false

if (Test-Path $commonIniPath) {
    $lines = Get-Content $commonIniPath
    foreach ($line in $lines) {
        if ($line -match '^Server=(.+)$') { $brokerServer = $Matches[1].Trim() }
        if ($line -match '^Login=(\d+)$') { $loginPresent = $true }
        if ($line -match '^Enabled=(\d+)$') { $algoEnabled = $Matches[1].Trim() }
    }
}

# Inspect latest MT5 MQL5 probe or tester logs for actual XAUUSD symbol properties if present
$probeCsv = Join-Path $TerminalDataDir "MQL5\Files\XAUUSD_Phase5\env_probe.csv"
if (-not (Test-Path $probeCsv)) {
    $fallbackProbe = "d:\algobot\Phase5\Reports\AutomatedTests\env_probe.csv"
    if (Test-Path $fallbackProbe) { $probeCsv = $fallbackProbe }
}
$symbolSpecs = @{}
if (Test-Path $probeCsv) {
    $csvRows = Import-Csv $probeCsv
    if ($csvRows -isnot [System.Array]) { $csvRows = @($csvRows) }
    if ($csvRows.Count -gt 0) {
        $row = $csvRows[-1]
        $symbolSpecs = @{
            AccountTradeMode   = $row.AccountTradeMode
            AccountMarginMode  = $row.AccountMarginMode
            AccountCurrency    = $row.AccountCurrency
            AccountLeverage    = $row.AccountLeverage
            Symbol             = $row.Symbol
            Digits             = $row.Digits
            Point              = $row.Point
            TickSize           = $row.TickSize
            TickValue          = $row.TickValue
            ContractSize       = $row.ContractSize
            VolumeMin          = $row.VolumeMin
            VolumeMax          = $row.VolumeMax
            VolumeStep         = $row.VolumeStep
            StopsLevel         = $row.StopsLevel
            FreezeLevel        = $row.FreezeLevel
            SpreadPoints       = $row.SpreadPoints
            ServerTime         = $row.ServerTime
            ServerToUtcHours   = $row.ServerToUtcHours
            ServerToLocalHours = $row.ServerToLocalHours
        }
    }
}

$mt5Install = "C:\Program Files\MetaTrader 5"
$hasTerminal   = Test-Path (Join-Path $mt5Install "terminal64.exe")
$hasMetaEditor = Test-Path (Join-Path $mt5Install "MetaEditor64.exe")

$envReport = [ordered]@{
    GeneratedAtUtc    = $nowUtc.ToString("yyyy-MM-ddTHH:mm:ssZ")
    GeneratedAtLocal  = $nowLocal.ToString("yyyy-MM-ddTHH:mm:ss")
    LocalTimeZone     = $localTz.Id
    LocalUtcOffsetHr  = $utcOffsetHours
    LondonOffsetHr    = $londonOffset
    LondonIsDST       = $londonDst
    EETOffsetHr       = $eetOffset
    EETIsDST          = $eetDst
    MT5TerminalExists = $hasTerminal
    MetaEditorExists  = $hasMetaEditor
    BrokerServer      = $brokerServer
    LoginConfigured   = $loginPresent
    TerminalAlgoFlag  = $algoEnabled
    IsDemoServerName  = ($brokerServer -match 'Demo')
    SymbolProbeLoaded = ($symbolSpecs.Count -gt 0)
    SymbolSpecs       = $symbolSpecs
}

$envReport | ConvertTo-Json -Depth 5 | Set-Content -Path $OutputJson -Encoding UTF8

$md = @()
$md += "# PHASE 5 DEMO ENVIRONMENT CHECKLIST"
$md += ""
$md += "- **Generated (UTC):** $($envReport.GeneratedAtUtc)"
$md += "- **Generated (Local):** $($envReport.GeneratedAtLocal) ($($envReport.LocalTimeZone), UTC+$($envReport.LocalUtcOffsetHr))"
$md += "- **London Time Offset:** UTC+$($londonOffset) (DST Active: $($londonDst))"
$md += "- **Broker EET (Eastern European Time) Offset:** UTC+$($eetOffset) (DST Active: $($eetDst))"
$md += "- **MT5 Terminal Found:** $($hasTerminal) | **MetaEditor64 Found:** $($hasMetaEditor)"
$md += "- **Configured Broker Server:** $($brokerServer) (Demo Server Check: $($envReport.IsDemoServerName))"
$md += "- **Terminal `[Experts] Enabled` Flag:** $($algoEnabled) *(0 = Safe Paper/Stopped until user arms live Demo chart)*"
$md += ""
if ($symbolSpecs.Count -gt 0) {
    $md += "## Verified MT5 Demo Symbol & Account Specifications"
    $md += "| Property | Value |"
    $md += "|---|---|"
    foreach ($k in $symbolSpecs.Keys) {
        $md += "| $k | $($symbolSpecs[$k]) |"
    }
} else {
    $md += "## Symbol Probe Status"
    $md += "Run MT5 `TestPhase5Safety.ex5` or Demo EA probe to populate `env_probe.csv` with live broker specifications."
}

$md -join "`r`n" | Set-Content -Path $OutputMd -Encoding UTF8
Write-Output "ENV_CHECKLIST_WRITTEN=$OutputMd"
