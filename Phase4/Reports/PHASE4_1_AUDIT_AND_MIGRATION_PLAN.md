# Phase 4.1 — Full Project Audit & Migration Plan

**Project**: XAUUSD Multi-EA Execution Architecture (`Phase 4`)  
**Date**: 2026-12-26  
**Status**: `PHASE 4.1 COMPLETE — AWAITING APPROVAL FOR PHASE 4.2`  
**Preservation Policy**: `Phase 1` (`d:\algobot\Experts\`, `d:\algobot\Include\`), `Phase 2` (`d:\algobot\Phase2\`, `d:\algobot\Phase2_Research\`), and `Phase 3` (`d:\algobot\Phase3\`) remain **100% unmodified**. All Phase 4 development is strictly isolated inside `d:\algobot\Phase4\`.

---

## 1. Workspace Inventory & Preservation Audit

Verified on disk (`d:\algobot`):

| Phase | Location | Verified Contents | Modification Policy |
|---|---|---|---|
| **Phase 1** | `d:\algobot\Experts\`, `d:\algobot\Include\` | `1` EA (`XAUUSD_EMA50_PaperEA.mq5`), `9` `.mqh` headers, `README.md` | **READ-ONLY / FROZEN** |
| **Phase 2** | `d:\algobot\Phase2\`, `d:\algobot\Phase2_Research\` | `1` EA (`XAUUSD_EMA50_Phase2EA.mq5`), `13` `.mqh` headers, research reports & scripts | **READ-ONLY / FROZEN** |
| **Phase 3** | `d:\algobot\Phase3\` | `1` EA (`XAUUSD_EMA50_Phase3EA.mq5`), `16` `.mqh` headers, `251` Backtest directories, `255` `.ini` configs, `6` Reports (`phase3_metrics.csv/.json`, architecture/acceptance/experiments/handover MDs), `5` Research scripts/docs, `0` files in `Phase3\Logs\` | **READ-ONLY / FROZEN** |
| **Root Guide** | `d:\algobot\STRATEGY_PRESETS_WHEN_TO_USE_GUIDE.txt` | User-facing preset selection guide (`Custom 0` + Presets `1..12`) | Preserved; mirrored into Phase 4 Docs |
| **Phase 4** | `d:\algobot\Phase4\` | Newly created (`Phase4\Reports\PHASE4_1_AUDIT_AND_MIGRATION_PLAN.md` first artifact) | **ACTIVE PHASE 4 WORKSPACE** |

### Verified Phase 3 Source Modules (`16` Headers + `1` EA)
1. `Phase3/Experts/XAUUSD_EMA50_Phase3EA.mq5` — EA inputs, `ResolveExperimentConfig()`, `ValidateInputs()`, `RejectOpportunity()`, `ProcessOpenSimulatedPositions()`, `ExecuteGroupEntry()`, `HandleCrossoverSignal()`, lifecycle (`OnInit`/`OnDeinit`/`OnTick`/`OnTester`).
2. `Phase3/Include/ExperimentConfig.mqh` — `ENUM_P3_EXPERIMENT_PRESET` (`0..12`), `SExperimentConfig`.
3. `Phase3/Include/EMAIndicator.mqh` — `CEMAIndicator` wrapping MT5 `iMA(..., 50, 0, MODE_EMA, PRICE_CLOSE)`.
4. `Phase3/Include/CrossoverSignal.mqh` — `ENUM_SIGNAL_DIRECTION`, `ENUM_ENTRY_SIGNAL_MODE`, `SCrossoverSignal`, `CCrossoverSignal` (Bar 1 & Bar 2 completed-candle evaluation with `m_lastEvaluatedBarTime` anti-duplicate guard).
5. `Phase3/Include/DynamicStopLoss.mqh` — `ENUM_SL_MODE`, `STradeLevels`, `NormalizePriceToTick`, dynamic buffer & fixed price levels, `SYMBOL_TRADE_STOPS_LEVEL` check.
6. `Phase3/Include/CandleQualityFilter.mqh` — `CCandleQualityFilter` (`Body/Range`, ATR-normalized range bounds).
7. `Phase3/Include/VolatilityFilter.mqh` — `CVolatilityFilter` (`iATR`, relative ATR, `500`-bar rolling ATR percentile, EMA extension, max SL risk in ATR).
8. `Phase3/Include/TrendFilter.mqh` — `CTrendFilter` (`emaSlopeN`, `M15` and `H1` `iMA` alignment).
9. `Phase3/Include/PullbackEntry.mqh` — `CPullbackEntry` (`PB_RETRACE_PCT_OF_RISK`, `PB_BREAK_CROSS_EXTREME`, 3-bar expiry, SL-touch invalidation).
10. `Phase3/Include/RiskManager.mqh` — `CRiskManager` (slippage, `ValidateAndNormalizeLot`, `OrderCalcProfit()` P/L calculation, daily rollover swap, group risk evaluation).
11. `Phase3/Include/PortfolioRiskManager.mqh` — `CPortfolioRiskManager` (`ENUM_CONCURRENCY_MODE`, slot caps, candle risk, portfolio open risk, daily loss, account drawdown).
12. `Phase3/Include/PaperTradingEngine.mqh` — `CPaperTradingEngine` (simulated groups, conservative SL-before-TP tick check, floating P/L, overnight swap).
13. `Phase3/Include/TradeGroupManager.mqh` — `CTradeGroupManager` (up to `MAX_GROUP_TRADES=16`, 3-trade group aggregation, streak tracking, circuit breaker).
14. `Phase3/Include/PerformanceTracker.mqh` — `CPerformanceTracker` (dual floating & closed drawdown, reconciled net P/L tracking).
15. `Phase3/Include/PersistenceManager.mqh` — `CPersistenceManager` (`VERSION=3` `state.dat` saving open sim trades, pending groups, loss streak, stats).
16. `Phase3/Include/CSVLogger.mqh` — `CCSVLogger` (`opportunities.csv`, `trades.csv`, `events.csv`).
17. `Phase3/Include/Dashboard.mqh` — `CDashboard` (chart status panel & signal markers; skips redraws in non-visual Strategy Tester).

---

## 2. Exact Preservation of All 12 Phase 3 Presets (`EMA50`)

All `12` presets + `Custom 0` defined in `Phase3/Include/ExperimentConfig.mqh` **must be migrated verbatim** into `XAUUSD_EMA50_Phase4EA.mq5` without modifying their IDs, enum values, parameters, R:R multiples, buffers, filters, pullback rules, `TradesPerOpportunity = 3`, or `MaxSimultaneousGroups = 3` sliding concurrency:

| ID | Exact Phase 3 Enum Identifier | Phase 3 Label / Profile | Key Research Status Note |
|---|---|---|---|
| `0` | `P3_CUSTOM_INPUTS` | `0. Custom Manual Inputs (Use inputs below)` | Uses explicit EA inputs verbatim |
| `1` | `P3_PRESET_SCALP_A35_B15` | `1. [Default] M5 Scalp A35-B15 (61% OOS WR, 75% Wk+, 15% Buf, 1:0.75)` | Verified in `verify_optA_default_oos`: `182` acc, `60.99%` WR, `+$963.13`, MaxDD `$323.61` (`0` errors / `0` warnings) |
| `2` | `P3_PRESET_SCALP_R125` | `2. M5 Scalp R125 [High-PF] (60.4% WR, PF 1.55-1.63, R>=1.25xATR, 1:0.75)` | Preserved verbatim (`1:0.75` R:R) |
| `3` | `P3_PRESET_SCALP_R125_B15` | `3. M5 Scalp R125-B15 [Low-DD] (59% WR, PF 1.44-1.57, MaxDD $307-$349)` | Preserved verbatim (`1:0.75` R:R, `15%` buffer) |
| `4` | `P3_PRESET_SCALP_RR090` | `4. M5 Scalp A35 [1:0.90 R:R] (54-56% WR, PF 1.36-1.39, +$2,564)` | Preserved verbatim (`1:0.90` R:R) |
| `5` | `P3_PRESET_BALANCED_RR15` | `5. M5 Balanced A35 [1:1.50 R:R] (42-43% WR, 1:1.50 TP, +$2,502)` | Preserved verbatim (`1:1.50` R:R) |
| `6` | `P3_PRESET_R125_RR15` | `6. M5 Balanced R125 [1:1.50 R:R] (43-44% WR, PF 1.32-1.36, +$2,259)` | Preserved verbatim (`1:1.50` R:R) |
| `7` | `P3_PRESET_SCALP_A35` | `7. M5 Scalp A35 [5% Buf] (59-60% WR, PF 1.41-1.45, +$2,565)` | Preserved verbatim (`1:0.75` R:R, `5%` buffer) |
| `8` | `P3_PRESET_SCALP_A25` | `8. M5 Scalp A25 [Most Trades] (59% WR, ATR>=25%, 661 Trades)` | Preserved verbatim |
| `9` | `P3_PRESET_SCALP_R100` | `9. M5 Scalp R100 [Strict 50% ATR] (58-60% WR, PF 1.48-1.50)` | Preserved verbatim |
| `10` | `P3_PRESET_SCALP_R090` | `10. M5 Scalp R090 [Low-Streak<=5] (ATR>=50%, R>=0.90)` | Preserved verbatim |
| `11` | `P3_PRESET_CLASSIC_RR30` | `11. M5 Classic 1:3 Runner (Body>=0.50, No PB)` | Preserved verbatim (`1:3` R:R) |
| `12` | `P3_PRESET_M15_SWING_PB` | `12. M15 Swing Pullback (Body>=0.50 + 25% PB, 1:3 R:R)` | Preserved verbatim (`M15`, `1:3` R:R, `25%` PB) |

**Research Honesty Requirement**:
- As documented in Phase 3 reports, the original strict `1:3` Phase 3 acceptance criteria (`>= 40%` group WR at `1:3` R:R with `PF >= 1.35`, `>= 300` OOS groups, `>= 70%` weekly profitability) were **not met** by the `1:3` runner candidates (`Preset 11` & `Preset 12`).
- Higher win-rate / PF presets (`1..4`, `7..10`) achieve `~54%–61%` WR using **`1:0.75` or `1:0.90` R:R**, while `5..6` use **`1:1.50` R:R** (`~42%–44%` WR). All `12` presets are preserved **as-is** in Phase 4 without parameter tampering, and documented research metrics remain strictly separated from future demo/live broker execution telemetry.

---

## 3. Audit of Phase 3 Risk, Concurrency & Protection Logic

Verified directly in Phase 3 code (`RiskManager.mqh`, `PortfolioRiskManager.mqh`, `TradeGroupManager.mqh`, `DynamicStopLoss.mqh`, `PersistenceManager.mqh`):
- **Sliding Concurrency (`MaxSimultaneousGroups = 3`)**: Allows up to `3` active opportunity groups; rejects a `4th` only while all `3` slots remain open; frees a slot immediately once any open group closes (`all 3 trades finalized`).
- **Group Risk & Portfolio Protections**:
  - `EnableMaximumGroupRisk` + `MaximumGroupRiskMoney` (`CRiskManager::EvaluateOpportunityRisk`).
  - `MaxPortfolioOpenRiskMoney` (planned group risk + sum of active worst-case open risk).
  - `MaxCandleRiskATR` (crossover SL risk capped vs `iATR`).
  - `MaxDailyLossMoney` (`m_dayStartRealizedNetPL` + `currentFloatingPL` vs server day boundary).
  - `MaxAccountDrawdownMoney` & `MaxAccountDrawdownPct` (floating DD tracking).
  - `MaximumConsecutiveLosingGroups` (`3` production / `1000` research) with `stoppedOnce` one-time stop transition, continued monitoring of already-open positions, binary persistence (`state.dat`), and manual reset (`ResetConsecutiveLossStop`).

---

## 4. Code-vs-Report Discrepancies & Phase 4 Broker-Execution Gaps

The audit identified **9 concrete discrepancies and missing safety requirements** that Phase 4 must resolve cleanly without altering Phase 3:

| # | Severity | Finding in Phase 3 Code / Docs | Phase 4 Resolution |
|---|---|---|---|
| 1 | **CRITICAL (Safety)** | **Zero Broker Account/Permission Validation**: No check for `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`, `ACCOUNT_TRADE_MODE`, `TERMINAL_TRADE_ALLOWED`, `ACCOUNT_TRADE_ALLOWED`, `MQL_TRADE_ALLOWED`, or `AllowRealAccountExecution == false` lock. | Enforce `AccountSafetyGuard.mqh` + `BrokerExecutionEngine.mqh`: reject Netting/Exchange accounts unconditionally, block real accounts unless `ExecutionMode == EXEC_BROKER_ORDERS && AllowRealAccountExecution == true`, default `EXEC_PAPER_TRADING = 0` & `AllowRealAccountExecution = false`. |
| 2 | **CRITICAL (Margin)** | **No `OrderCalcMargin()` / Free Margin Preflight**: `RiskManager.mqh` never checks `OrderCalcMargin()` across a 3-trade group or 3–8 trade QuickScalping batch against `ACCOUNT_MARGIN_FREE`. | Add `MarginManager.mqh` calculating aggregate required margin for the entire proposed group/batch plus configurable free-margin reserve (`FreeMarginReservePct` / `MinFreeMarginMoney`) before any order fires. |
| 3 | **HIGH (Volume)** | **`SYMBOL_VOLUME_LIMIT` Missing**: `CRiskManager::ValidateAndNormalizeLot()` checks `MIN`, `MAX`, and `STEP` (and cleanly rejects rounding mismatch), but omits `SYMBOL_VOLUME_LIMIT` (cumulative open + pending symbol volume). | Add `SYMBOL_VOLUME_LIMIT` check including existing EA/symbol exposure in `RiskManager.mqh`. |
| 4 | **HIGH (Stops/Freeze)** | **`SYMBOL_TRADE_FREEZE_LEVEL` Missing**: `DynamicStopLoss.mqh` checks `SYMBOL_TRADE_STOPS_LEVEL`, but not `SYMBOL_TRADE_FREEZE_LEVEL` or live Bid/Ask side-specific distance + tick normalization before broker order placement/modification. | Add `StopLevelValidator.mqh` validating `STOPS_LEVEL`, `FREEZE_LEVEL`, tick increments, price digits, and direction (`Bid`/`Ask`); reject without silently widening SL past risk budget. |
| 5 | **HIGH (Restart Safety)** | **Daily P/L Baseline Not Persisted**: `CPersistenceManager` (`VERSION=3`) persists open simulated trades, pending groups, streak, and overall stats, but does **not** persist `m_dayStartRealizedNetPL` or the active server date key. A restart mid-day resets daily loss measurement to `0`. | Upgrade `PersistenceManager.mqh` to `VERSION=4` persisting `dayKey`, `dayStartRealizedNetPL`, execution mode metadata, MagicNumber, and broker ticket mappings. |
| 6 | **MEDIUM (Recovery)** | **No Broker Reconciliation / `OnTradeTransaction()`**: Phase 3 only tracks internal `SSimTrade` tickets; it lacks `PositionsTotal()`, `HistorySelect()`, `HistoryDealsTotal()`, deal retcode/partial-fill/commission/swap reconciliation, and orphan/partial-group recovery. | Implement `TradeTransactionManager.mqh` + `PositionRecoveryManager.mqh` + `OrderMetadata.mqh` (`MagicNumber`, structured comment e.g. `G123_T1`, persisted position/deal IDs). Block new group creation while unreconciled state exists. |
| 7 | **MEDIUM (Concurrency Edge)** | **`CONCURRENCY_DIR_RESTRICTED` Condition**: In `Phase3/Include/PortfolioRiskManager.mqh` line `183`, `(oppCnt > 0 && pending >= (m_maxSameDirGroups + m_maxOppositeDirGroups))` skips the combined cap when `oppCnt == 0`, relying on `MaxSimultaneousGroups`. Preserved in EMA50 unless `same + opp` invariant needs tightening with explicit tests. | Preserve EMA50 Option A sliding behavior (`MaxSimultaneousGroups = 3`), add explicit combined check guard & unit/integration verification in `PortfolioRiskManager.mqh`. |
| 8 | **LOW (Config/Docs)** | **Input Comment & Spread Default Mismatch**: `XAUUSD_EMA50_Phase3EA.mq5` comments `RiskRewardRatio` as `"1:3 Take Profit multiple"` while Presets `1..10` override to `0.75/0.90/1.50`; `EnableMaxSpreadFilter` defaults `false` (`50.0`) because `50` pts rejected `8/9` profitable OOS rollover breakouts. | Document preset overrides clearly in `XAUUSD_EMA50_Phase4EA.mq5` comments and Phase 4 preset tables; keep spread guard cleanly configurable (`MaxAllowedSpreadPoints`) per EA. |
| 9 | **LOW (Reports/Logs)** | **Report Sync Lag**: `PHASE3_ARCHITECTURE.md` still references earlier `0..8` preset notes & `$1/$3` wording, `phase3_metrics.csv` (`202` rows) stops prior to final Option A/R125 directories inside `Phase3\Backtests\`, and `Phase3\Logs\` has `0` files (`agent.log` kept inside each `Backtests\` folder). | Keep Phase 3 frozen; maintain synchronized reports, CSV logs, and runtime logs inside `Phase4\Reports\` and `Phase4\Logs\`. |

---

## 5. Phase 4 Modular Architecture & Migration Plan

### 5.1 Target Directory Layout (`d:\algobot\Phase4\`)

```text
Phase4/
  Experts/
    XAUUSD_EMA50_Phase4EA.mq5        (Independent EMA50 EA — 12 presets + dual mode)
    XAUUSD_QuickScalpingEA.mq5       (Independent Quick Scalping EA — 3-8 basket)
    XAUUSD_VWAP9EMA_EA.mq5           (Independent VWAP + EMA9 EA)

  Include/
    Execution/
      ExecutionTypes.mqh             (Leaf enums/structs: ENUM_EXECUTION_MODE, Fill/Reject results)
      IExecutionEngine.mqh           (Abstract interface: paper & broker engines)
      PaperExecutionEngine.mqh       (Migrated Phase 3 CPaperTradingEngine — zero CTrade calls)
      BrokerExecutionEngine.mqh      (CTrade + filling mode + retcode + bounded retries + hedge/real lock)

    Risk/
      AccountSafetyGuard.mqh         (Hedge mode, trade mode, permissions, AllowRealAccountExecution lock)
      StopLevelValidator.mqh         (STOPS_LEVEL, FREEZE_LEVEL, tick-size & Bid/Ask stop validation)
      MarginManager.mqh              (OrderCalcMargin() + free-margin reserve preflight for groups/batches)
      RiskManager.mqh                (Migrated + upgraded with SYMBOL_VOLUME_LIMIT & broker specs)
      PortfolioRiskManager.mqh       (Migrated + cross-EA open-risk monitor via MagicNumber namespaces)

    Trading/
      OrderMetadata.mqh              (Leaf MagicNumber namespaces, structured comments G123_T1 / B45_T1)
      TradeGroupManager.mqh          (Migrated 3-trade group & basket aggregation + streak breaker)
      TradeTransactionManager.mqh    (OnTradeTransaction deal/order/SL/TP/partial/commission/swap sync)
      PositionRecoveryManager.mqh    (Startup rebuild via PositionsTotal + HistorySelect + HistoryDealsTotal + disk)

    Persistence/
      PersistenceManager.mqh         (Upgraded VERSION=4 binary state incl. daily P/L baseline & tickets)

    Reporting/
      CSVLogger.mqh                  (Migrated + execution mode / ticket / retcode audit columns)
      PerformanceTracker.mqh         (Migrated dual floating/closed DD & group P/L reconciliation)
      Dashboard.mqh                  (Migrated native MQL5 panel; displays PAPER vs BROKER + Magic clearly)

    Strategies/
      EMA50/
        ExperimentConfig.mqh         (Verbatim 12 Phase 3 presets + Custom 0)
        EMAIndicator.mqh
        CrossoverSignal.mqh
        DynamicStopLoss.mqh
        CandleQualityFilter.mqh
        VolatilityFilter.mqh
        TrendFilter.mqh
        PullbackEntry.mqh
      QuickScalping/
        QuickScalpingSignal.mqh      (M5 bias + M1 pullback/momentum + spread/ATR gates)
        BasketManager.mqh            (3-8 batch sizing, fixed total basket risk budget, net TP/SL/timeout)
      VWAP9EMA/
        VWAPCalculator.mqh           (Internal tick-volume Typical Price VWAP with server midnight reset)
        VWAP9EMASignal.mqh           (Closed-candle EMA9 vs VWAP crossover + single-trigger guard)

  Config/
  Logs/
  Backtests/
  Reports/
  Research/
```

### 5.2 Dependency & Independence Rules
1. **Zero Circular Includes**:
   - **Layer 0 (Leaf)**: `ExecutionTypes.mqh`, `OrderMetadata.mqh`.
   - **Layer 1 (Validators & Persistence)**: `AccountSafetyGuard.mqh`, `StopLevelValidator.mqh`, `MarginManager.mqh`, `PersistenceManager.mqh`, `CSVLogger.mqh`, `PerformanceTracker.mqh`.
   - **Layer 2 (Risk & Trading State)**: `RiskManager.mqh`, `PortfolioRiskManager.mqh`, `TradeGroupManager.mqh`.
   - **Layer 3 (Execution & Recovery)**: `IExecutionEngine.mqh`, `PaperExecutionEngine.mqh`, `BrokerExecutionEngine.mqh`, `TradeTransactionManager.mqh`, `PositionRecoveryManager.mqh`, `Dashboard.mqh`.
   - **Layer 4 (Strategies)**: `Strategies/EMA50/*`, `Strategies/QuickScalping/*`, `Strategies/VWAP9EMA/*` (strictly isolated from one another; share only downward helper types if needed).
   - **Layer 5 (Top-Level EAs)**: Each `.mq5` wires only its own `Strategies/<Name>/` + shared core.
2. **Independent `MagicNumber` Namespaces** (overridable by input, non-overlapping defaults):
   - `XAUUSD_EMA50_Phase4EA`: `MAGIC_EMA50_BASE = 410000` (owned range `[410000..410999]`).
   - `XAUUSD_QuickScalpingEA`: `MAGIC_SCALP_BASE = 420000` (owned range `[420000..420999]`).
   - `XAUUSD_VWAP9EMA_EA`: `MAGIC_VWAP_BASE = 430000` (owned range `[430000..430999]`).
   - Shared `PortfolioRiskManager` inspects live broker positions belonging to **all managed namespaces** (`[410000..439999]`) for account-level open risk & daily loss limits, while **never closing or modifying positions outside the calling EA's own MagicNumber**.
3. **Dual-Mode Execution Safety Contract**:
   - `EXEC_PAPER_TRADING = 0` is default in **all three EAs**. Zero `CTrade` / `OrderSend` / `PositionOpen` path may execute when in paper mode.
   - `AllowRealAccountExecution = false` is default in **all three EAs**. On `ACCOUNT_TRADE_MODE_REAL`, any attempt to run `EXEC_BROKER_ORDERS` without `AllowRealAccountExecution == true` rejects entries cleanly and logs the safety reason.
   - Non-Hedge accounts (`ACCOUNT_MARGIN_MODE != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`) reject broker execution immediately.

---

## 6. Strict Phase 4 Execution Sequence

| Sub-Phase | Scope | Exit Gate |
|---|---|---|
| **PHASE 4.1** | Full project audit & migration plan (**CURRENT**) | This document reviewed & approved before coding |
| **PHASE 4.2** | Shared Core (`Execution/`, `Risk/`, `Trading/`, `Persistence/`, `Reporting/`) | Compile-clean shared modules + safety unit-test script |
| **PHASE 4.3** | Migrate `Strategies/EMA50/` & build `XAUUSD_EMA50_Phase4EA.mq5` (`12` presets + Custom `0` + dual mode) | Zero compilation warnings/errors |
| **PHASE 4.4** | Verify EMA50 EA in paper mode, demo broker mode, real-account/netting/margin/stops safety rejections, and restart recovery | All safety & recovery tests pass with evidence |
| **PHASE 4.5** | Build `XAUUSD_QuickScalpingEA.mq5` + `QuickScalpingSignal` + `BasketManager` (M1+M5, 3–8 basket, fixed basket risk budget) | Compiles & passes Strategy Tester + safety tests |
| **PHASE 4.6** | Build `XAUUSD_VWAP9EMA_EA.mq5` + `VWAPCalculator` + `VWAP9EMASignal` (internal tick-volume VWAP, server midnight reset, closed candles) | Compiles & passes Strategy Tester + safety tests |
| **PHASE 4.7** | Independent testing, paper-vs-broker comparison, final deliverables & reports (`Phase4/Reports/`) | Complete verified test matrix & final Phase 4 sign-off report |

---

## 7. Ready for Next Approval

Phase 4.1 is complete. Confirm to proceed to **PHASE 4.2** (building the shared Phase 4 Execution, Risk, Recovery, Persistence, and Reporting core).
