# PHASE 5 ARCHITECTURE SPECIFICATION

**Project:** XAUUSD Multi-EA Algorithmic Trading System  
**Phase:** Phase 5 — Broker Demo Forward Testing, Execution Validation & Deployment Readiness  
**Workspace:** `d:\algobot\Phase5\` (Isolated from unmodified `Phase1/`, `Phase2/`, `Phase3/`, `Phase4/`)

---

## 1. Architectural Separation & Isolation

Phase 5 preserves the multi-EA execution architecture established in Phase 4 while isolating all Phase 5 verification artifacts, telemetry extensions, tests, and demo configurations inside `Phase5/`.

### Active Expert Advisors
| EA | File | MagicNumber | Status | Role |
|---|---|---|---|---|
| **EMA50 Primary** | `Experts/XAUUSD_EMA50_Phase5EA.mq5` | `410000` | ACTIVE PRIMARY | Preserves all 12 Phase 3 presets + Custom 0 + Profiles 1..4 (Exclude London 10:00-14:59 EET & Hybrid London Sweep), 3 trades/group, sliding 3-slot concurrency |
| **VWAP + 9 EMA Companion** | `Experts/XAUUSD_VWAP9EMA_EA.mq5` / `XAUUSD_VWAP9EMA_Phase5EA.mq5` | `430000` | ACTIVE COMPANION | `StrategyPreset = 1` (London 10:00 VWAP, Overlap 15:00-19:00 EET, ATR >= $5, RR 1:2, Spread guard <= 35 pts) |
| **Quick Scalping** | Excluded from Phase 5 | `420000` | DEVELOPMENT HOLD | Archived in `Phase4/` only; excluded from demo trading & capital allocation (historical PF 0.41-0.89) |

---

## 2. Phase 5 Core Module Upgrades (`Phase5/Include/`)

All shared modules remain backwards-compatible for existing execution paths while adding Phase 5 telemetry and Demo-only locks:

1. **`Risk/AccountSafetyGuard.mqh`**
   - Adds `RequireDemoAccountOnly` gate (default `true` in Phase 5 EAs).
   - Enforces `ACCOUNT_TRADE_MODE_DEMO`, `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`, valid symbol, and terminal/account/EA trading permissions before every broker order.
   - Real accounts, Netting accounts, and Exchange accounts are strictly rejected.

2. **`Execution/ExecutionTypes.mqh` & `Execution/BrokerExecutionEngine.mqh`**
   - Records microsecond-resolution timing (`GetMicrosecondCount()`): `signalToSubmitMs`, `submitToResponseMs`, `totalLatencyMs`.
   - Captures `requestedPrice`, `execPrice`, signed slippage (`actualFill - expectedExecutable` for BUY/SELL) and adverse slippage in price units and points.
   - Tracks `execRetcode`, `partialClosedVolume`, `partialRealizedPL`, and `externalStopModifiedCount`.
   - Monitors `ProcessTick()` for **R5 (partial close)** and **R8 (external SL/TP modification)** without overwriting manual risk-reducing changes.

3. **`Trading/PositionRecoveryManager.mqh` & `Trading/TradeTransactionManager.mqh`**
   - Startup reconciliation R1-R8 via `PositionsTotal()`, `HistorySelect()`, `HistorySelectByPosition()`, and persisted `state.dat` (`VERSION=4`).
   - Reconciles partial closes, offline closures, missing persisted metadata, and prevents duplicate entries before recovery completes.

4. **`Reporting/CSVLogger.mqh`, `Reporting/PerformanceTracker.mqh`, `Reporting/Dashboard.mqh`**
   - Routes Phase 5 files under `MQL5/Files/XAUUSD_Phase5/<Strategy>/<Symbol_TF_Magic>/` (isolated from `XAUUSD_Phase4/`).
   - Adds `execution_quality.csv` logging per broker order execution/rejection.
   - Aggregates signed/absolute slippage distribution (`mean`, `median`, `p90`, `p95`, `max`, positive/negative counts) and execution latency.
   - Renders Phase 5 Dashboard (`PAPER`, `DEMO`, `BLOCKED`, `RECOVERY`, `RISK HALT`, `DEVELOPMENT HOLD`) with live Account Margin, Execution Latency/Slippage, and Loss Streak state.

---

## 3. Shared Cross-EA Risk Core

`PortfolioRiskManager` scans broker positions across `[410000..439999]` (excluding unrelated manual/external MagicNumbers):
- Per-strategy open SL risk cap (`MaxPortfolioOpenRiskMoney`)
- Combined cross-EA open SL risk cap (`MaxSharedAccountOpenRiskMoney`)
- Daily realized + floating loss halt (`MaxDailyLossMoney`)
- Account drawdown halt (`MaxAccountDrawdownMoney`)
- Cross-EA isolation rule: an EA may block its own new entries if account limits are reached, but NEVER closes or modifies positions owned by another EA or manual trader.
