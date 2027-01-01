param(
    [string]$Phase5Root = "d:\algobot\Phase5"
)

$ErrorActionPreference = "Stop"

function Get-Percentile($sortedArr, [double]$p) {
    if ($sortedArr.Count -eq 0) { return 0.0 }
    $idx = ($sortedArr.Count - 1) * $p
    $lo = [Math]::Floor($idx)
    $hi = [Math]::Ceiling($idx)
    if ($lo -eq $hi) { return [double]$sortedArr[$lo] }
    return [double]$sortedArr[$lo] + ($idx - $lo) * ([double]$sortedArr[$hi] - [double]$sortedArr[$lo])
}

$execDir = Join-Path $Phase5Root "Reports\ExecutionQuality"
New-Item -ItemType Directory -Force -Path $execDir | Out-Null

$execCsvs = @()
foreach ($sub in @("Logs", "Reports\ExecutionQuality", "Reports\AutomatedTests")) {
    $p = Join-Path $Phase5Root $sub
    if (Test-Path $p) {
        $execCsvs += Get-ChildItem -Path $p -Recurse -Filter "execution_quality.csv" -ErrorAction SilentlyContinue
    }
}

$summaryRows = @()
foreach ($f in $execCsvs) {
    $rows = Import-Csv $f.FullName
    if ($rows.Count -eq 0) { continue }
    $absSlips = @()
    $signedSlips = @()
    $lats = @()
    $posCount = 0; $negCount = 0; $zeroCount = 0; $rejCount = 0
    $spreadLe25 = 0; $spreadGt25 = 0

    foreach ($r in $rows) {
        if ($r.RejectReason -and $r.RejectReason.Trim() -ne "") { $rejCount++; continue }
        $s = [double]$r.SignedSlippagePoints
        $a = [double]$r.AbsSlippagePoints
        $lat = [double]$r.TotalLatencyMs
        $sp = [double]$r.SpreadPoints
        $signedSlips += $s
        $absSlips += $a
        $lats += $lat
        if ($s -gt 0.0001) { $posCount++ } elseif ($s -lt -0.0001) { $negCount++ } else { $zeroCount++ }
        if ($sp -le 25.0) { $spreadLe25++ } else { $spreadGt25++ }
    }

    $sortedAbs = $absSlips | Sort-Object
    $avgAbs = if ($sortedAbs.Count -gt 0) { ($sortedAbs | Measure-Object -Average).Average } else { 0.0 }
    $medAbs = Get-Percentile $sortedAbs 0.50
    $p90Abs = Get-Percentile $sortedAbs 0.90
    $p95Abs = Get-Percentile $sortedAbs 0.95
    $maxAbs = if ($sortedAbs.Count -gt 0) { $sortedAbs[-1] } else { 0.0 }
    $avgLat = if ($lats.Count -gt 0) { ($lats | Measure-Object -Average).Average } else { 0.0 }

    $summaryRows += [PSCustomObject]@{
        Source          = $f.Directory.Name
        FilledOrders    = $absSlips.Count
        RejectedOrders  = $rejCount
        SpreadLE25      = $spreadLe25
        SpreadGT25      = $spreadGt25
        AvgAbsSlipPts   = [Math]::Round($avgAbs, 2)
        MedianAbsSlip   = [Math]::Round($medAbs, 2)
        P90AbsSlip      = [Math]::Round($p90Abs, 2)
        P95AbsSlip      = [Math]::Round($p95Abs, 2)
        MaxAbsSlip      = [Math]::Round($maxAbs, 2)
        FavorableFills  = $posCount
        AdverseFills    = $negCount
        AvgLatencyMs    = [Math]::Round($avgLat, 3)
    }
}

$outCsv = Join-Path $execDir "execution_quality_summary.csv"
$summaryRows | Export-Csv -Path $outCsv -NoTypeInformation -Encoding UTF8
Write-Output "EXEC_SUMMARY_WRITTEN=$outCsv ROWS=$($summaryRows.Count)"
