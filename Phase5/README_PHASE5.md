# XAUUSD Multi-EA System — Phase 5 (Broker Demo Forward Testing & Execution Validation)

Phase 5 validates `XAUUSD_EMA50_Phase5EA` (`Magic 410000`) and `XAUUSD_VWAP9EMA_Phase5EA` (`Magic 430000`) under controlled MT5 Demo execution while enforcing strict safety locks (`ExecutionMode = 0` Paper default, `AllowRealAccountExecution = false`, `RequireDemoAccountOnly = true`).

## Directory Layout
- `Experts/`: `XAUUSD_EMA50_Phase5EA.mq5`, `XAUUSD_VWAP9EMA_Phase5EA.mq5` (`QuickScalping` remains excluded on `DEVELOPMENT HOLD` in `Phase4/`).
- `Include/`: Upgraded Phase 5 shared execution/risk/recovery/reporting modules (non-destructive copy; `Phase1-4/` untouched).
- `Config/`: Demo and Paper-safe `.set` presets with calibrated `50 pt` (EMA50) and `35 pt` (VWAP9EMA) spread guards.
- `Tests/`: 5 automated `.mq5` validation suites (`Safety`, `Execution`, `Recovery`, `CrossEA`, `Reporting`).
- `Scripts/`: PowerShell environment validator, log collector, and Markdown/CSV report generator.
- `Documentation/` & `Reports/`: Audit, architecture, test results, compile logs, and final readiness report.

## Quick Commands
1. **Validate MT5 Environment**:
   `powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\ValidatePhase5Environment.ps1`
2. **Collect Demo Logs & Metrics**:
   `powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\CollectForwardTestData.ps1`
3. **Generate Updated Phase 5 Report**:
   `powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\GeneratePhase5Report.ps1`

## Important Safety Note
Live Real-Money trading is strictly disabled across Phase 5 (`RequireDemoAccountOnly = true`). Do not declare live strategy readiness until 2-4 weeks of live Demo forward data completes `PHASE5_ACCEPTANCE_CRITERIA.md`.
