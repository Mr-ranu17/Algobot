# Phase 5.1 — Full Source Code Audit & Gap Analysis

**Audit Date**: 2026-12-29  
**Audited Baseline**: `d:\algobot\Phase4\` & pre-existing skeleton in `d:\algobot\Phase5\`  
**Preserved Folders (`Unmodified`)**: `Phase1/`, `Phase2/`, `Phase3/`, and original `Phase4/` assets

---

## A. Actual Workspace Inventory

### 1. Shared Core Modules (`Phase4/Include/` — `17` non-strategy files verified)
- **Execution (`4`)**: `ExecutionTypes.mqh`, `IExecutionEngine.mqh`, `PaperExecutionEngine.mqh`, `BrokerExecutionEngine.mqh` (`846` lines)
- **Risk (`5`)**: `AccountSafetyGuard.mqh` (`185` lines), `MarginManager.mqh`, `StopLevelValidator.mqh`, `RiskManager.mqh`, `PortfolioRiskManager.mqh` (`384` lines)
- **Trading & Recovery (`4`)**: `OrderMetadata.mqh`, `TradeGroupManager.mqh`, `TradeTransactionManager.mqh` (`249` lines), `PositionRecoveryManager.mqh` (`312` lines)
- **Persistence (`1`)**: `PersistenceManager.mqh` (`VERSION = 4` verified)
- **Reporting (`3`)**: `PerformanceTracker.mqh`, `CSVLogger.mqh`, `Dashboard.mqh` (`319` lines)

### 2. Strategy Modules (`Phase4/Include/Strategies/` — `12` files verified)
- **EMA50 (`8`)**: `EMAIndicator.mqh`, `CrossoverSignal.mqh`, `DynamicStopLoss.mqh`, `CandleQualityFilter.mqh`, `VolatilityFilter.mqh`, `TrendFilter.mqh`, `PullbackEntry.mqh`, `ExperimentConfig.mqh` (`12` Phase 3 presets + `Custom 0` intact)
- **QuickScalping (`2`)**: `QuickScalpingSignal.mqh`, `BasketManager.mqh`
- **VWAP9EMA (`2`)**: `VWAPCalculator.mqh`, `VWAP9EMASignal.mqh`

### 3. Expert Advisors & Magic Numbers
| EA Entrypoint | MagicNumber | Status | Presets / Profiles | Default Mode & Real-Account Lock |
|---|---:|---|---|---|
| `XAUUSD_EMA50_Phase4EA.mq5` | `410000` | ACTIVE PRIMARY | `12` presets + `0` Custom; `TradingProfile` (`0..4`: Default `2` Exclude London `10–14 EET`, `3` Hybrid Sweep `1.50 R:R`) + `UseCustomManualRR` | `EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution=false` |
| `XAUUSD_VWAP9EMA_EA.mq5` | `430000` | ACTIVE OVERLAP COMPANION | `StrategyPreset = 1` (`VWAPResetHour=10`, Overlap `15–19 EET`, `ATR>=$5`, `1:2 R:R`) | `EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution=false` |
| `XAUUSD_QuickScalpingEA.mq5` | `420000` | DEVELOPMENT HOLD | Excluded from Demo/Live; dashboard labeled `[DEV HOLD]` | `EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution=false` |

### 4. Pre-Existing `Phase5/` Skeleton Found During Audit
- Contains raw copies of `Phase4` headers (`29` files) + `XAUUSD_EMA50_Phase5EA.mq5` (identical copy of `XAUUSD_EMA50_Phase4EA.mq5`) + `XAUUSD_VWAP9EMA_Phase5EA.mq5` (identical copy of `XAUUSD_VWAP9EMA_EA.mq5`).
- Contains an empty `0`-byte file: `Phase5/Include/Risk/LiveCanaryGuard.mqh` (unimplemented; must NOT bypass Phase 5 real-account ban).
- **Missing directories**: `Phase5/Documentation/`, `Phase5/Config/`, `Phase5/Reports/`, `Phase5/Logs/`, `Phase5/Tests/`, `Phase5/Scripts/`, `Phase5/README_PHASE5.md`.

### 5. Verified Automated Tests & Compile Status (Post-Latest-Edit)
- All `6` Phase 4 targets compiled cleanly (`0 errors, 0 warnings`).
- `TestPhase4Core.mq5`: `22 PASS / 0 FAIL`
- `TestPhase4_4Integration.mq5`: `23 PASS / 0 FAIL`
- `TestPhase4_7CrossEA.mq5`: `7 PASS / 0 FAIL`

---

## B. Spread Audit (`Spread = 22–25 pts` Analysis)
Measured from real-tick Broker OOS runs (`2026.09.01–2026.12.18`):
- `p4_exp1a_block_10_14_BRK_OOS`: `AvgSpr = 30.8 pts` (`Min 13.0`, `Max 113.0`), `<=25 pt` share = **`46.0%`** (`207` trades: **`68.1%` WR, `+$617.37`**; `>25 pt` slice `243` trades: `59.3%` WR, `+$545.34`).
- `p4_hyb_ema_10_15_rr150_BRK_OOS`: `AvgSpr = 30.5 pts` (`Min 13.0`, `Max 113.0`), `<=25 pt` share = **`45.0%`** (`216` trades: **`68.1%` WR, `+$637.89`**; `>25 pt` slice `264` trades: `56.8%` WR, `+$473.64`).
- `verify_vwap_p1_oos_pos3_brk`: `AvgSpr = 19.1 pts` (`Min 13.0`, `Max 34.0`), `<=25 pt` share = **`76.9%`** (`120` trades: `32.5%` WR, `+$50.49`; `>25 pt` slice `36` trades: `33.3%` WR, `+$81.63`).
- **Critical Finding**: `22–25 pt` spreads favor BOTH models (`68.1%` WR on EMA50). However, setting a strict `MaxAllowedSpreadPoints = 25.0` filter on `MetaQuotes-Demo` would block `~54–55%` of EMA50 trades (which still earned `+$474–$545` OOS at `26–50 pts`). A spike-guard around `35.0–50.0` pts preserves normal fills while blocking extreme `>50–113 pt` spikes — or `25.0` pts can be used explicitly when running on fixed tight-spread `22–25 pt` broker feeds.

---

## C. Identified Technical Gaps Between Phase 4 Code & Phase 5 Requirements
1. **Execution Telemetry Gap (`BrokerExecutionEngine.mqh`, `ExecutionTypes.mqh`, `CSVLogger.mqh`)**:
   - Missing per-order **requested quote (`Bid/Ask` at submission)**, signed & absolute **slippage (points & price)**, percentiles (`median/p90/p95/max`), **monotonic microsecond latency (`GetMicrosecondCount()` signal->submit & submit->response ms)**, and **retcode/retry logging** into a dedicated execution CSV.
2. **Recovery R5 (Partial Close) & R8 (External Manual SL/TP Mod) Gaps (`PositionRecoveryManager.mqh`, `BrokerExecutionEngine.mqh`, `TradeTransactionManager.mqh`)**:
   - **R5**: Live `lotSize` updates when reduced, but partial-close realized P/L from intermediate `DEAL_ENTRY_OUT` deals is not tracked prior to final position closure.
   - **R8**: `BrokerExecutionEngine::ProcessTick()` syncs floating profit & volume, but does not detect, log, or update `tr.stopLoss` / `tr.takeProfit` when modified externally via MT5 terminal while running (leaving `GetTotalOpenSLRiskMoney()` reading stale cached `m_openTrades[i].stopLoss` until fetched per-ticket, wait — `GetTotalOpenSLRiskMoney` reads `PositionGetDouble(POSITION_SL)` live, but `m_openTrades[i]` cached fields + event log + group recovery state are not notified of manual SL/TP edits).
3. **Phase 5 Dashboard Gap (`Dashboard.mqh`)**:
   - Missing Account-Level row (`Balance`, `Equity`, `Free/Used Margin`, `Portfolio Open Risk`, `Active EAs`), Execution Telemetry row (`Last Order/Fill`, `Avg/p95 Slippage`, `Avg Latency`, `Rejects`, `Recovery Status`), and standardized status labels (`PAPER`, `DEMO`, `BLOCKED`, `RECOVERY`, `RISK HALT`, `DEVELOPMENT HOLD`).
4. **Demo-Only Policy Option (`AccountSafetyGuard.mqh`)**:
   - `ValidateLiveEnvironment` permits `REAL` when `allowRealAccountExecution=true`. Phase 5 requires an explicit Demo-Only enforcement option so Phase 5 forward testing can NEVER permit real-account trading even if a toggle is misconfigured.
5. **Missing Phase 5 Artifacts & Harnesses**:
   - All `Phase5/Tests/TestPhase5*.mq5`, `Phase5/Scripts/*.ps1`, `Phase5/Config/*.set`, and `Phase5/Documentation/*.md` deliverables remain to be authored/verified (and `0`-byte `LiveCanaryGuard.mqh` should be replaced/removed cleanly as out-of-scope for Phase 5 Demo-only validation).
6. **Physical Live Demo Forward Time (`2–4 Weeks`)**:
   - Requires continuous live MT5 Demo terminal runtime; cannot be simulated instantaneously in Strategy Tester and must be honestly reported as `PENDING / IN PROGRESS` until real Demo forward samples accumulate.
