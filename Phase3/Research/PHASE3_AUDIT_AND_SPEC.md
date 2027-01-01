# Phase 3 — Step 1 & Step 2: Project Audit & Formal Research Specification

**Project**: XAUUSD EMA50 Algorithmic Trading System — Phase 3 Research & Validation  
**Date**: 2026-12-23  
**Workspace**: `d:\algobot\Phase3\` (strictly isolated; Phase 1 `d:\algobot\Experts\`, `d:\algobot\Include\` and Phase 2 `d:\algobot\Phase2\`, `d:\algobot\Phase2_Research\` preserved unmodified)  
**Execution Policy**: Internal paper trading only — **zero live broker orders** (`OrderSend`, `CTrade`, `PositionOpen`, etc. strictly excluded).

---

## 1. Step 1 Audit of Existing Phase 1 & Phase 2 Implementation

### 1.1 Module Inventory & Verification
Inspected all MQL5 files in `Experts/`, `Include/`, `Phase2/Experts/`, `Phase2/Include/`, plus `README.md`, `Phase2_Research/PHASE2_RESEARCH_REPORT.md`, `Phase2_Research/PHASE2_EXPERIMENTS_REPORT.md`, `PROJECT_SUMMARY_REPORT.md`, and audit Python scripts (`audit_phase1.py`, `compare_overlap.py`, `summarize_experiments.py`):
- **Safety confirmed**: Zero real broker order calls exist anywhere in Phase 1 or Phase 2. All simulated trades stay inside `CPaperTradingEngine`.
- **No-lookahead confirmed**: `CCrossoverSignal::Evaluate()` uses `CopyRates(m_symbol, m_timeframe, 1, 2, rates)` and `CEMAIndicator::GetCompletedPair()` starting at shift `1` (`Bar 1` = latest completed, `Bar 2` = previous completed), guarded by `m_lastEvaluatedBarTime`.
- **Drawdown accounting confirmed**: `CPerformanceTracker::UpdateEquityDrawdown(g_paperEngine.GetTotalFloatingPL())` runs on every tick, tracking peak equity and maximum drawdown **inclusive of unrealized floating P/L and simulated commission**.
- **Consecutive-loss stop confirmed**: `CTradeGroupManager::OnTradeClosed()` finalizes a group only when `closedTradesCount >= expectedTradeCount`, updates streak (`LOSS`: `+1`, `WIN`: reset `0`, `BREAKEVEN`: unchanged), freezes the stop transition cleanly (`stoppedOnce`), persists via `CPersistenceManager::SaveState/LoadState`, and continues monitoring already-open simulated positions.

---

## 2. Exact Recovery of Phase 2 `25%` Pullback Implementation

Recovered verbatim from `d:\algobot\Phase2\Include\PullbackEntry.mqh` and `d:\algobot\Phase2\Experts\XAUUSD_EMA50_Phase2EA.mq5`:

1. **Reference price / range used for retracement**:
   - In `CPullbackEntry::QueueSignal(...)` (`PullbackEntry.mqh` lines 134–144), for mode `PB_RETRACE_PCT_OF_RISK`, retracement is measured as a percentage of **`riskDist = MathAbs(signalTickEntry - stopLoss)`**, where:
     - `signalTickEntry` is the market entry quote immediately upon crossover bar confirmation (`tick.ask` for BUY, `tick.bid` for SELL).
     - `stopLoss` is the crossover-candle structural SL (`CrossoverLow - 5% buffer` for BUY; `CrossoverHigh + 5% buffer` for SELL).
   - It is **not** a percentage of candle `(High - Low)` range alone and does **not** use `EMA50` as the target price.
2. **BUY `25%` retracement formula**:
   ```mql5
   double riskDist = MathAbs(signalTickEntry - stopLoss);
   double offset   = riskDist * (m_retracePct / 100.0); // m_retracePct = 25.0
   target = NormalizePriceToTick(m_symbol, signalTickEntry - offset);
   ```
3. **SELL `25%` retracement formula**:
   ```mql5
   double riskDist = MathAbs(signalTickEntry - stopLoss);
   double offset   = riskDist * (m_retracePct / 100.0); // m_retracePct = 25.0
   target = NormalizePriceToTick(m_symbol, signalTickEntry + offset);
   ```
4. **EMA50 proximity requirement**:
   - **None**. `PullbackEntry.mqh` does not require price to touch or stay near `EMA50`.
5. **What constitutes a confirmed pullback**:
   - Evaluated tick-by-tick in `CPullbackEntry::CheckTick(...)` (lines 189–205):
     - **BUY trigger**: `tick.ask <= m_pending.targetEntryPrice && tick.ask > m_pending.stopLoss`
     - **SELL trigger**: `tick.bid >= m_pending.targetEntryPrice && tick.bid < m_pending.stopLoss`
6. **Invalidation rules**:
   - Evaluated before trigger check in `CheckTick(...)` (lines 180–187):
     - **BUY invalidated**: `tick.bid <= m_pending.stopLoss` → returns `-1` (`"Pullback invalidated (price reached SL before entry)"`).
     - **SELL invalidated**: `tick.ask >= m_pending.stopLoss` → returns `-1` (`"Pullback invalidated (price reached SL before entry)"`).
   - Additionally in `XAUUSD_EMA50_Phase2EA.mq5`:
     - If a newer crossover signal fires while a prior pullback is pending (`g_pullback.HasPending()`), `HandleCrossoverSignal` cancels the old pending pullback (`g_pullback.Cancel()`).
     - If concurrency cap, `EnablePaperTrading == false`, `EnableTrading == false`, or loss-limit stop triggers while pending, `OnTick()` cancels it.
7. **Three-bar expiry mechanics**:
   - `QueueSignal(...)` records `m_pending.queuedBarTime = iTime(m_symbol, m_timeframe, 0)` (the opening time of the bar immediately following the closed crossover bar) and `m_pending.barsElapsed = 0`.
   - In `CheckTick(...)` (lines 166–176), each time `currentBar0Time > m_pending.queuedBarTime`, `queuedBarTime` advances and `barsElapsed++`. When `barsElapsed >= m_expiryBars` (`3`), `CheckTick` returns `-1` (`"Pullback confirmation expired after 3 bars"`). Thus the setup remains alive across the confirmation bar-open bar (`barsElapsed=0`) and 2 subsequent M5 bars (`barsElapsed=1, 2`), expiring upon the open of the 3rd subsequent bar (`barsElapsed=3`, i.e., `3` M5 bars = 15 minutes max wait after confirmation).
8. **Entry price and resulting TP calculation**:
   - Entry occurs **immediately on the triggering pullback tick** (`tick.ask` for BUY, `tick.bid` for SELL) via `ExecuteGroupEntry(...)`.
   - `StopLoss` stays fixed at the crossover-candle structural level (`Low - 5% buffer` / `High + 5% buffer`), while `TakeProfit` is computed **from the actual pullback fill price**: `TP = Entry ± 3.0 * |ActualEntry - StopLoss|`. This tightens risk per group (`SL` distance shrinks ~25% without cutting reward-to-risk ratio below `1:3`).

---

## 3. Code-vs-Report Discrepancies & Gaps Found During Audit

| # | Area | Finding / Discrepancy | Phase 3 Resolution |
|---|---|---|---|
| 1 | **Silent Pullback Cancellations** | In `XAUUSD_EMA50_Phase2EA.mq5`, when a new crossover cancels an existing pending pullback (`g_pullback.Cancel()`) or `OnTick()` cancels due to concurrency/stop limits, **no `REJECTED` row** was written to `opportunities.csv` and `totalOpportunities` ≠ `accepted + rejected` (e.g., `exp7a_pb_retrace25`: `3821` total vs `1554 + 2258 = 3812`, `9` silently dropped). | In Phase 3, cancelling a pending pullback due to superseding crossover, expiry, invalidation, or state change **must** log a `REJECTED` opportunity record with an explicit reason so `Total == Accepted + Rejected + StillPending` reconciles cleanly. |
| 2 | **Tick Modeling Bias (`Model=1` vs `Model=4`)** | Phase 2 8-month IS (`exp7a`: `33.91%` WR) and 3.5-month OOS (`oos_exp7a`: `31.62%` WR) used `Model=1` (`1-min OHLC`), which overstated pullback fill accuracy vs `Model=0` (`Every tick`: `26.22%` M5, `33.33%` M15). Neither Phase 1 nor Phase 2 ran `Model=4` (`Every tick based on real ticks`). | Probe of `MetaQuotes-Demo` verified **12 full months of real ticks (`Model=4`) from `2025.12.18` to `2026.12.18`** (`627.21 MB`, `.tkc` files `202512`..`202612`). All Phase 3 acceptance tests will run on `Model=4` (`Every tick based on real ticks`). |
| 3 | **Missing Slippage & Swap Modeling** | Phase 1/2 simulated Bid/Ask spread and round-trip commission (`$7.00/lot`), but omitted configurable **slippage** and **overnight swap**. | Phase 3 `PaperTradingEngine` & `RiskManager` will simulate configurable entry/exit slippage (points/price) and overnight triple-Wednesday / daily swap based on symbol specs (`SYMBOL_SWAP_LONG`, `SYMBOL_SWAP_SHORT`, `SYMBOL_SWAP_MODE`, `SYMBOL_SWAP_ROLLOVER3DAYS`), plus report cost-sensitivity stress runs. |
| 4 | **Phase 2 EA Default Preset** | `XAUUSD_EMA50_Phase2EA.mq5` defaults `StrategyPreset = PRESET_FIXED_DOLLAR_1_3` (`Commission=0`), whereas Phase 2 research tables used `SL_DYNAMIC_CANDLE_BUFFER (5%)` + `$7/lot`. | Phase 3 uses clean explicit inputs / `ExperimentConfig.mqh` defaulting to the Phase 3 primary baseline (`M5`, `EMA50`, `Body/Range >= 0.50`, `Pullback 25%`, `5% Buffer SL`, `1:3 R:R`, `$7/lot` round-trip commission). |
| 5 | **Non-Visual Tester Speed Bottleneck** | Calling `CDashboard::Update()` (`ObjectSet*` + `ChartRedraw`) on **every tick** inside non-visual Strategy Tester caused 12-month `Model=4` runs to stall (>2.5 hours for ~100M ticks). | Phase 3 skips all chart object creation/updates and `ChartRedraw()` when running non-visual Strategy Tester (`g_isTester && !MQLInfoInteger(MQL_VISUAL_MODE)`). |
| 6 | **Phase 2 Consecutive Loss Guard State on Tester vs Live** | Phase 3 requires both Production mode (`MaximumConsecutiveLosingGroups = 3` + persistence/manual restart) and Research Expectancy mode (`MaximumConsecutiveLosingGroups = 1000`). Both must share exact accounting and never fabricate group classification. | Preserved and exposed cleanly via `P3_RiskProtectionMode` / `MaximumConsecutiveLosingGroups`. |

---

## 4. Phase 3 Formal Research Specification

### 4.1 Historical Data & Chronological Split (Verified)
- **Symbol**: `XAUUSD` (`MetaQuotes-Demo`, Hedge Account, USD account currency).
- **Tick Modeling**: **`Model=4` ("Every tick based on real ticks")** exclusively for all Phase 3 experiments.
- **Verified Real-Tick Span**: **`2025.12.18 00:00` to `2026.12.18 00:00`** (`365` calendar days = `12.0` months, `627.21 MB` real ticks `202512.tkc`–`202612.tkc`). Real ticks prior to `2025.12.18` are not served by `MetaQuotes-Demo` (verified `ticks data begins from 2025.12.18 00:00` in MT5 Tester log).
- **Chronological 70% / 30% Split**:
  - **In-Sample (IS — ~70%, `256` days)**: **`2025.12.18` to `2026.08.31`**
  - **Out-of-Sample Holdout (OOS — ~30%, `109` days)**: **`2026.09.01` to `2026.12.18`**
  - *Sample Size Check*: Prompt targets `>= 300` completed OOS groups. If an experiment produces `< 300` completed OOS groups (expected on `M15` or heavily filtered `M5` over `3.6` months), it **must** be classified `INCONCLUSIVE — MORE DATA REQUIRED` unless it fails a quantitative gate outright (in which case report both failure and sample limitation honestly).

### 4.2 Cost & Execution Assumptions
- **Baseline Cost**: Actual historical bid/ask spread + **`$7.00` per 1.00 lot round-trip commission** (`$0.07` per `0.01` lot trade, `$0.21` per 3-trade group) + overnight broker swap simulation enabled (`SimulateSwap = true`).
- **Adverse Cost Sensitivity Stress Test**: Baseline + **`$10.00/lot` commission** + **`5` points (`$0.05`) adverse slippage per entry and per exit** (`10` points round-trip slippage).

### 4.3 Group Accounting & Tie-Breaker Rules
- Every accepted group opens `3` simulated trades of `0.01` lot each (`0.03` lot total).
- Group result is finalized only after all `3` trades close:
  - `NetGroupPL = Sum(trade.grossPL - trade.commission + trade.swap)`
  - `NetGroupPL > +1e-6` → `WIN`; `NetGroupPL < -1e-6` → `LOSS`; `|NetGroupPL| <= 1e-6` → `BREAKEVEN`.
- Ambiguous tick tie-breaker: if SL and TP are both crossed on the same tick/quote jump, **Stop Loss is evaluated first** (conservative assumption).

### 4.4 Controlled Experiment Matrix (`One Variable at a Time`)

| Experiment ID | Variant Description | Hypothesis Tested |
|---|---|---|
| **`P3-BASE-P2`** | Baseline Reproduction: M5 EMA50 + `Body/Range >= 0.50` + `25%` Pullback (`3` bars) + `5%` Buffer SL + `1:3` R:R + `1` Active Group | Verify exact reproduction of Phase 2 best M5 setup on `Model=4` real ticks. |
| **`P3-A`** | Primary M5 Candidate: `M5` EMA50 + `Body/Range >= 0.50` + `25%` Pullback (`3` bars) + `5%` Buffer SL (`P3-BASE-P2` in clean Phase 3 harness with swap tracking) | Primary Phase 3 anchor benchmark (`H_A`: pullback reduces entry extension vs EMA50). |
| **`P3-B`** | `P3-A` + Volatility-Normalized Candle Range & Outlier-Risk Filter (e.g., `CrossoverRange / ATR(14)` within `[MinRangeATRMult, MaxRangeATRMult]` or capped structural SL risk) | Test `H_B` & `H_D`: eliminate sub-ATR chop and extreme news-spike SL outliers without fixed dollar drift. |
| **`P3-C`** | `P3-A` + Multi-Bar EMA50 Slope Filter (`N = 10` bars, aligned with trade direction) | Test whether directional EMA50 momentum helps once pullback entries are used. |
| **`P3-D`** | `P3-A` + `M15 EMA50` Trend Alignment (`M15 Bar1.Close > M15 Bar1.EMA50` for BUY, opposite for SELL) | Test whether HTF M15 alignment cuts counter-trend whipsaws on real ticks. |
| **`P3-E`** | Secondary `M15` Candidate: `M15` EMA50 Crossover + `Body/Range >= 0.50` + `25%` Pullback (`3` M15 bars) + `5%` Buffer SL + `1` Active Group | Evaluate `M15` setup (`33.33%` WR in 1-mo Phase 2) over 12 months real ticks. |
| **`P3-F`** | Controlled Concurrency A: `P3-A` with `MaxActiveGroups = 1` (explicit 1-group benchmark) | Single-group exposure control. |
| **`P3-G`** | Controlled Concurrency B: `P3-A` with `MaxSameDirGroups = 1`, `MaxOppositeDirGroups = 1` (`<= 2` hedged directional groups max) | Test Hypothesis `C` & Phase 2 overlap finding (allow opposite reversal without same-dir pyramiding). |
| **`P3-H`** | Controlled Concurrency C: `P3-G` (or `MaxActiveGroups = 3`) + Portfolio Max Open Risk Cap (`MaxPortfolioOpenRiskMoney`) | Verify whether portfolio-wide open SL risk cap controls tail drawdown under controlled concurrency. |
| **`P3-PB40`** | Pullback Retracement Comparison: `P3-A` with `40%` retracement (`3` bars) vs `25%` retracement | Compare fill rate vs R:R tightening (`40%` vs `25%`) on real ticks. |
| **`P3-A-CB3`** | Production Circuit-Breaker Simulation on top/primary candidate(s): `MaximumConsecutiveLosingGroups = 3` | Compare real-world 3-loss halt behavior vs full-sample `1000`-limit expectancy. |

*(Only after single-variable IS evaluation identifies candidates that improve IS expectancy/PF without degrading stability will any justified combination be evaluated on IS and tested once on the 30% OOS holdout.)*

### 4.5 Formal Acceptance Criteria (Locked — Never Modified After Viewing Results)

| Metric | Primary Acceptance Gate |
|---|---|
| Opportunity-Group Win Rate (IS & OOS) | **`>= 40.00%`** |
| Reward-to-Risk Ratio | **Preferred `1:3`** (`3.0`) |
| Profit Factor (IS & OOS) | **`>= 1.35`** |
| Net Expectancy (after spread, `$7/lot` comm, swap) | **`> $0.00`** per group |
| OOS Completed Groups Sample Size | **`>= 300`** groups (if `< 300` and no gate fails → `INCONCLUSIVE — MORE DATA REQUIRED`) |
| Drawdown | Controlled within account risk budget |
| Weekly Consistency *(proposed research rule)* | **`>= 70%`** of active weeks profitable |
| Profit Concentration *(proposed research rule)* | Single best week **`<= 25%`** of total validation net profit |
| Cost Sensitivity | Net profitable under `$10/lot` comm + `5` pts/side (`10` pts RT) slippage |

**Decision Rule**:
- Fails any primary gate → **`FAIL — RETURN TO RESEARCH`**
- Passes all quantitative gates, but OOS groups `< 300` → **`INCONCLUSIVE — MORE DATA REQUIRED`**
- Passes all quantitative gates AND OOS groups `>= 300` → **`PASS`**
