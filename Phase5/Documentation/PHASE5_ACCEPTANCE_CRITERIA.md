# PHASE 5 ACCEPTANCE CRITERIA

Phase 5 separates **Technical Readiness Gates** from **Live Forward Strategy Acceptance Gates**. Both must pass before Phase 6 (Canary Live Deployment) can be considered.

---

## 1. Technical Readiness Gates (Verifiable Immediately)

| Gate | Pass Criteria | Target Output |
|---|---|---|
| **T1 — Compilation** | All Phase 5 EAs and all 5 test suites compile cleanly with `0 errors, 0 warnings` | `Reports/Compile/` |
| **T2 — Account & Safety Locks** | Paper default (`0`), `AllowRealAccountExecution=false`, `RequireDemoAccountOnly=true`; Real/Netting/Exchange accounts rejected 100% of the time | `Reports/AutomatedTests/` |
| **T3 — Execution Quality Telemetry** | `execution_quality.csv` populated with ReqPrice, FillPrice, Signed/Abs Slippage (pts & $), Signal->Submit ms, Submit->Response ms, Retcode | `Reports/ExecutionQuality/` |
| **T4 — Restart & Recovery (R1-R8)** | All 8 recovery cases pass without duplicate groups, phantom risk, or overwritten manual SL/TP changes | `Reports/Recovery/` |
| **T5 — Cross-EA Portfolio Risk** | EMA50 (`410000`) & VWAP9EMA (`430000`) enforce shared open risk cap while preserving strict per-Magic ownership | `Reports/Risk/` |
| **T6 — Spread Slice Transparency** | Execution reports slice `<=25 pts` (baseline cost target) vs `26-50 pts` (elevated spike guard) separately | `Reports/ExecutionQuality/` |

---

## 2. Forward Demo Strategy Gates (Requires 2-4 Weeks Live Demo Data)

| Gate | Pass Criteria | Current Status |
|---|---|---|
| **F1 — Minimum Duration** | >= 2-4 weeks continuous live Demo forward execution | **INCONCLUSIVE / PENDING FORWARD DATA** |
| **F2 — Minimum Sample Size** | Statistically meaningful completed groups per active EA (`>= 30` EMA50 groups, `>= 20` VWAP9EMA groups minimum on Demo) | **INCONCLUSIVE / PENDING FORWARD DATA** |
| **F3 — Realized Net Expectancy** | Positive Net Profit & Profit Factor >= 1.25 net of live Demo commission, spread, slippage, and swap | **INCONCLUSIVE / PENDING FORWARD DATA** |
| **F4 — Execution Slippage Bounds** | Median adverse slippage within acceptable tolerance (`<= 10 pts`), 95th percentile bounded, zero unhandled orphan orders | **INCONCLUSIVE / PENDING FORWARD DATA** |
| **F5 — DST & Session Alignment** | Confirmed London Open / Overlap server clock alignment across timezone/DST transitions | Verified in `ValidatePhase5Environment.ps1`; live observation ongoing |
