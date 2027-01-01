param(
    [string]$TerminalDataDir = "C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075",
    [string]$Phase5Root      = "d:\algobot\Phase5"
)

$ErrorActionPreference = "Stop"

$srcBase = Join-Path $TerminalDataDir "MQL5\Files\XAUUSD_Phase5"
$testerAgentFiles = "C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Tester\D0E8209F77C8CF37AD8BF550E51FF075\Agent-127.0.0.1-3000\MQL5\Files\XAUUSD_Phase5"

$destEma  = Join-Path $Phase5Root "Logs\EMA50"
$destVwap = Join-Path $Phase5Root "Logs\VWAP9EMA"
$destCore = Join-Path $Phase5Root "Logs\SharedCore"
New-Item -ItemType Directory -Force -Path $destEma, $destVwap, $destCore | Out-Null

$copied = 0
foreach ($rootPath in @($srcBase, $testerAgentFiles)) {
    if (Test-Path $rootPath) {
        Get-ChildItem -Path $rootPath -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($rootPath.Length).TrimStart('\')
            $targetDir = $destCore
            if ($rel -match 'EMA50') { $targetDir = $destEma }
            elseif ($rel -match 'VWAP9') { $targetDir = $destVwap }
            $outPath = Join-Path $targetDir $rel
            New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null
            Copy-Item -Path $_.FullName -Destination $outPath -Force
            $copied++
        }
    }
}

Write-Output "COLLECTED_FILES=$copied"
