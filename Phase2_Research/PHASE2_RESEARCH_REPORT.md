# Phase 2 — Research & Performance Diagnosis Report

**Project**: XAUUSD EMA50 Algorithmic Trading Bot  
**Baseline Preserved**: `d:\algobot\Experts\` & `d:\algobot\Include\` (unmodified)  
**Preserved Baseline Artifacts**: `d:\algobot\Phase2_Research\baseline_snapshot\`  
**Overlapping Comparison Artifacts**: `d:\algobot\Phase2_Research\overlap_comparison\`  
**Audit Scripts**: `d:\algobot\Phase2_Research\audit_phase1.py`, `d:\algobot\Phase2_Research\compare_overlap.py`

> **Important Scope Note**: This report evaluates a **1-month historical window (`2026.11.18–2026.12.18`, 5,775 M5 bars / 7,023,613 ticks)** with `$0` baseline commission. One month of data is **insufficient to claim long-term profitability**. Phase 2 code changes will not be implemented until this plan is reviewed and approved.

---

## 1. Phase 1 Independent Audit Report (Task 1 & Task 2)

### 1.1 Implementation Audit
Inspection of all Phase 1 source modules (`XAUUSD_EMA50_PaperEA.mq5` and 9 `.mqh` headers) confirms:
- **Zero live broker order calls**: No `OrderSend`, `CTrade`, `PositionOpen`, or `PositionClose` exists anywhere; all execution is handled inside `CPaperTradingEngine`.
- **Completed-candle evaluation**: `CCrossoverSignal::Evaluate()` calls `CopyRates(..., 1, 2, ...)` and `CEMAIndicator::GetCompletedPair()` starting at shift `1` (`Bar 1` and `Bar 2`), guarded by `m_lastEvaluatedBarTime`.
- **Tick-level floating drawdown tracking**: `CPerformanceTracker::UpdateEquityDrawdown()` (`PerformanceTracker.mqh` lines 160–169) computes `equityPL = totalRealizedNetPL + currentFloatingPL` on **every tick** in `ProcessOpenSimulatedPositions()`. Therefore, **the reported `$682.17` Max Drawdown DOES include unrealized floating losses on open simulated positions** (whereas closed-group-only realized Max Drawdown was **`$422.79`**).
- **Exact P/L reconciliation**: `opportunities.csv` and `trades.csv` reconcile with **0 mismatches** and **`$0.000000` difference** (`321` trades = `107 × 3`, summing to `$96.63`).
- **Live demo persistence verified**: In `baseline_snapshot\demo\`, `state.dat` restored Group #1 across `DEINIT reason=9` (`18:44:48`) → `INIT` (`20:36:57`), closed Trades #1–3 at `SL = 3594.31` (`-$9.39`), and survived 3 timeframe changes (`DEINIT reason=3`).

### 1.2 Independent Verification of Baseline Metrics (`2026.11.18–2026.12.18`, 5% Buffer, `AllowOverlappingGroups = false`)

| Metric | Reported | Independently Audited | Notes |
|---|---:|---:|---|
| Total signals detected | 453 | **453** | `107` accepted + `346` rejected |
| Accepted opportunities | 107 | **107** | `63` BUY, `44` SELL |
| Rejected opportunities | 346 | **346** | All `346` rejected due to active pending group |
| Individual simulated trades | 321 | **321** | Exact `3` trades per accepted group |
| Winning / Losing / Breakeven | 27 / 80 / 0 | **27 / 80 / 0** | `15` BUY wins (`23.8%`), `12` SELL wins (`27.3%`) |
| Win rate | 25.23% | **25.2336%** | Breakeven at 1:3 R:R = `25.00%` |
| Gross profit | — | **$1,908.09** | Average win: **$70.67** (median `$63.09`) |
| Gross loss | — | **-$1,811.46** | Average loss: **-$22.64** (median `-$17.14`) |
| Net profit (`$0` comm) | +$96.63 | **+$96.63** | BUY `-$53.04`, SELL `+$149.67` |
| Profit factor | — | **1.0533** | Marginal above `1.00`; fragile to costs |
| Max drawdown (floating-inclusive) | $682.17 | **$682.17** | Closed-group-only Max DD = **`$422.79`** |
| Max consecutive losing groups | — | **13** | Streak counts: `{1:13, 2:3, 3:1, 6:4, 8:1, 13:2}` |
| Average holding time (all) | — | **261.40 min** | Median `27.62 min`, max `17,258.70 min` (`287.6 hrs`) |
| Average holding time (WIN vs LOSS) | — | **236.85 vs 269.69 min** | Median: **WIN `65.50 min` vs LOSS `14.84 min`** |
| Largest winning group | — | **+$190.26** | Opp #49 (`BUY`, `52.3 hrs`, range `$19.92`) |
| Largest losing group | — | **-$211.47** | Opp #245 (`BUY`, `287.6 hrs`, range `$67.57`) |
| Trade-to-group reconciliation diff | $0.0000 | **$0.000000** | 0 mismatches across 107 groups / 321 trades |

### 1.3 Weekly and Daily P/L Breakdown (Baseline `AllowOverlappingGroups = false`)

**Weekly P/L**:
- `2026-W47`: `5` Wins, `10` Losses → **`+$74.85`**
- `2026-W48`: `8` Wins, `37` Losses → **`-$101.46`**
- `2026-W49`: `12` Wins, `25` Losses → **`+$352.65`**
- `2026-W50`: `0` closed trades (**entire week blocked by Opp #245 remaining open 12 days**)
- `2026-W51`: `2` Wins, `8` Losses → **`-$229.41`**

**Daily P/L (by group close date)**:
`11-18: +$45.75` | `11-19: -$10.53` | `11-20: +$39.63` | `11-23: +$95.19` | `11-24: -$85.53` | `11-25: -$94.23` | `11-26: +$27.54` | `11-27: -$44.43` | `11-30: -$80.13` | `12-01: +$124.53` | `12-02: +$242.52` | `12-03: -$46.98` | `12-04: +$112.71` | `12-16: -$148.38` | `12-17: -$81.03`.

---

## 2. Losing-Trade Diagnosis (Task 3)

### 2.1 Observed Feature Comparison (`80` Losing vs `27` Winning Groups)

| Feature | Winning Mean (Median) | Losing Mean (Median) | Diagnostic Finding |
|---|---:|---:|---|
| 1-bar EMA slope (`aligned`) | `0.1263` (`0.0896`) | `0.1535` (`0.0951`) | **Redundant**: `107/107` signals had positive 1-bar EMA slope because `EMA[1] = α·Close[1] + (1-α)·EMA[2]`. Multi-bar slope is required. |
| Distance Entry → EMA50 | `$3.19` (`$2.34`) | `$3.85` (`$2.39`) | Losing entries average **20.7% farther** from EMA50 (chasing extended candles). |
| Crossover candle range | `$8.35` (`$6.86`) | `$8.27` (`$6.30`) | Range `$2–$6` (`46` trades): **`19.6%` WR, `-$115.68`**; Range `>= $6` (`61` trades): **`29.5%` WR, `+$212.31`**. |
| Spread at entry (points) | `17.4` (`15.0`) | `16.4` (`15.0`) | Spread did **not** cause the losses (median identical at `15` pts = `$0.15`). |
| Time to hit TP or SL | `236.9m` (`65.5m`) | `269.7m` (`14.8m`) | **Half of all losses hit SL within 14.8 minutes** (immediate whipsaw reversals). |
| Opposite crossover while open | `9/27` (`33.3%`) | **`47/80` (`58.8%`)** | **`31/80` (`38.8%`)** of losing trades saw an opposite EMA crossover within `<= 30 min`. |

### 2.2 Critical Structural & Data Observations
1. **Extreme Outlier Risk (`Opp #245`)**: At `2026.12.04 15:35:00`, an oversized `$67.57` candle created a `-$211.47` loss (`~9.3×` the median loss of `$17.14`) and tied up the bot for `287.6` hours (`12` days).
2. **Small-Range Chop**: Candles with range `< $6.00` (`46/107` trades = `43%` of entries) lost `-$115.68` at a `19.6%` win rate.
3. **Insufficient Data in Phase 1 Logs (No Guessing)**: Phase 1 `opportunities.csv` does **not** record Bar 1 `Open`, Bar 2 `Open`, `ATR`, or bar-by-bar post-entry closes. Therefore, **`Crossover candle body size`**, **`ATR at entry`**, and **`Previous candle direction`** cannot be measured from Phase 1 CSVs alone and will be logged directly in the Phase 2 diagnostic harness.

---

## 3. Overlap vs Non-Overlap Comparison (Task 4)

A controlled Strategy Tester comparison (`2026.11.18–2026.12.18`, `5%` buffer, `MaximumConsecutiveLosingGroups = 100`) produced the following empirical comparison:

| Metric | Non-Overlapping (`false`) | Overlapping (`true`) | Difference / Impact |
|---|---:|---:|---|
| Accepted / Rejected | `107 / 346` | **`453 / 0`** | `4.23×` more trades (`1,359` vs `321` trades) |
| Win rate | `25.23%` (`27/107`) | **`26.27%` (`119/453`)** | `+1.04%` higher WR |
| Profit factor | `1.0533` | **`1.1055`** | Still fragile (~`1.11`) |
| Gross P/L (`$0` comm) | `+$96.63` | **`+$655.68`** | `+$559.05` higher gross |
| Net P/L @ `$7/lot` RT comm | `+$74.16` (`$22.47` comm) | **`+$560.55` (`$95.13` comm)** | Higher net, `4.23×` higher fee drag |
| Net P/L @ `$10/lot` RT comm | `+$64.53` (`$32.10` comm) | **`+$519.78` (`$135.90` comm)** | — |
| Floating Max Drawdown | `$682.17` | **`$1,077.93`** | **+58% larger drawdown** (`$422.79` vs `$687.93` closed-only) |
| Max consecutive losses | `13` | **`16`** | Long chop streaks in both |
| Max simultaneous open groups | `1` (`3` trades, `0.03` lots) | **`6` (`18` trades, `0.18` lots)** | `6×` peak exposure (`5` simultaneous BUYs max) |
| Max simultaneous SL risk | `$211.47` | **`$341.58`** | Exceeds single-group risk cap |

### Key Overlap Insights
1. **Why 346 Signals Were Rejected**: Out of `346` blocked signals in baseline, **`152` (`43.9%`) were same-direction** and **`194` (`56.1%`) were opposite-direction** reversals. Notably, `140` of those signals occurred during Week 50 while `Opp #245` was stuck open (`-$442.53` chop week in the overlapping run).
2. **Repeated Same-Direction vs Opposite-Direction Signals (Crucial Finding)**:
   Breaking down the `453` overlapping entries by active state at entry:
   - **Standalone (no prior active group)**: `70` trades → `19` Wins (`27.14%`), **`+$234.33`**
   - **Opposite-direction only open (fresh reversal)**: `146` trades → `40` Wins (`27.40%`), **`+$476.19`**
   - **Same-direction already open (pyramiding into chop)**: `237` trades → `60` Wins (`25.32%`), **`-$54.84`**
   - **Conclusion**: Repeated **same-direction** stacking adds risk and loses money (`-$54.84`), whereas allowing an **opposite-direction reversal** (or capping same-direction active groups to `1` while allowing `1` opposite) captured `+$476.19` of missed moves.
3. **Group Risk Protection Limitation Under Overlap**: Phase 1's `EnableMaximumGroupRisk` only checks *one* group at a time. With `AllowOverlappingGroups = true`, 6 groups under a `$50` per-group cap could still accumulate **`$300–$341.58`** of simultaneous open risk. Phase 2 must add an optional **Portfolio Max Open Risk Cap** if any overlap (even opposite-direction) is allowed.

---

## 4. Controlled Phase 2 Experiment Plan (Task 5 & Task 6)

### Testing Protocol (Applies to Every Experiment)
- **Dataset**: Minimum **6–12 months** of `XAUUSD` `M5` (`Every tick based on real ticks` / `Every tick`), split into **In-Sample (70%)** and **Out-of-Sample (30%)** validation.
- **Realistic Cost Model**: Include **`$7.00` per 1.00 lot round-trip** commission in all Phase 2 tests (never evaluate at `$0` commission).
- **Consecutive-Loss Guard Mode**: Run research evaluations with `MaximumConsecutiveLosingGroups = 1000` to measure full-sample expectancy, and separately verify `MaximumConsecutiveLosingGroups = 3` survival/reset behavior.
- **Single-Variable Rule**: Test **one variable at a time** against the Phase 1 baseline (`DynamicBufferPercent = 5.0` vs `10.0`, `Commission = $7.00/lot`) before combining winners.
- **Evaluation Criteria (No Blind 70% Win-Rate Target)**: Judge every experiment on **Expectancy ($/group & R-multiple)**, **Profit Factor (>= 1.35 target)**, **Max Floating Drawdown**, **Return / Max DD ratio**, **Weekly stability**, and **Out-of-Sample retention**.

### Recommended Experiment Order (Highest Signal-to-Noise First)

1. **Exp 0 — Diagnostic Baseline & Cost Calibration (Control)**
   - Extend logging in `Phase2` to capture `CrossoverBody`, `PrevDirection`, `ATR(14)`, multi-bar `EMA50` slope, and `MaxOpenPortfolioRisk`, and establish the 6–12 month `$7/lot` control baseline (both `AllowOverlappingGroups = false` and `MaxSameDirectionGroups = 1` / opposite-allowed).
2. **Exp 1 — Crossover Candle Size & Group Risk Cap Filter (Outlier & Micro-Chop Elimination)**
   - *Hypothesis*: Rejecting tiny chop candles (`< MinCandleRange` / `ATR` fraction) and extreme news spikes (`EnableMaximumGroupRisk = true` at `$40–$75` or `MaxCandleRange`) eliminates outliers like `Opp #245` (`-$211.47`) and `< $6` chop (`-$115.68`).
3. **Exp 2 — ATR Volatility & Body-Ratio Filter**
   - *Hypothesis*: Requiring `ATR(14)` above a minimum threshold and a decisive crossover body (`Body / Range >= threshold`) filters dead consolidation whipsaws.
4. **Exp 3 — Multi-Bar EMA 50 Slope Filter**
   - *Hypothesis*: Requiring `EMA50[1] - EMA50[1+N]` (`N = 10..20` M5 bars) to align with trade direction avoids flat EMA crossings (correcting Phase 1's redundant 1-bar slope).
5. **Exp 4 — Higher-Timeframe Trend Confirmation (`M15` EMA 50)**
   - *Hypothesis*: Taking M5 crossovers only in the direction of `M15` EMA 50 alignment cuts counter-trend whipsaws.
6. **Exp 5 — Higher-Timeframe Trend Confirmation (`H1` EMA 50)**
   - *Hypothesis*: Compare `H1` EMA 50 alignment independently against `M15` EMA 50 to evaluate trade-frequency vs win-rate tradeoff.
7. **Exp 6 — Dynamic Buffer Percentage Re-Sweep (`3%–20%`)**
   - *Hypothesis*: Re-test `DynamicBufferPercent` *after* chop/outlier filters are known, checking whether `5%` remains optimal on filtered setups.
8. **Exp 7 — Pullback Confirmation Entry**
   - *Hypothesis*: Wait for price to retrace toward EMA 50 (or break crossover candle high/low) within `K` bars instead of entering extended candles (`mean $3.85` away on losses).
9. **Exp 8 — Three-Trade Partial-Profit & Breakeven Management**
   - *Hypothesis*: Allocate the 3 trades across scaled targets (e.g., `T1 = 1:1` + move SL to breakeven on `T2/T3`, `T2 = 1:2`, `T3 = 1:3`) to convert fast reversals (`38.8%` flipping within 30m) into wins/breakevens and measure impact on win rate, expectancy, and drawdown.

---

## 5. Technical Implementation Proposal for Phase 2 (Task 7)

To preserve Phase 1 completely intact (`Experts/XAUUSD_EMA50_PaperEA.mq5` and `Include/*.mqh` untouched):
- **Separate Workspace Directory**: Create `d:\algobot\Phase2\Experts\XAUUSD_EMA50_Phase2EA.mq5` and `d:\algobot\Phase2\Include\...` (or copy unchanged Phase 1 modules cleanly and add Phase 2 modules), keeping `d:\algobot\Experts\` and `d:\algobot\Include\` frozen as the Phase 1 reference.
- **Proposed New Modular Headers (`Phase2\Include\`)**:
  1. `TrendFilter.mqh`: Multi-bar `EMA50` slope + optional `M15` and `H1` `iMA(..., 50, MODE_EMA, PRICE_CLOSE)` alignment checks.
  2. `VolatilityFilter.mqh`: `iATR()` handle, min/max candle range, min body-to-range ratio, and max EMA-extension distance checks.
  3. `PullbackEntry.mqh`: Pending signal state machine waiting up to `N` bars for controlled pullback or breakout confirmation before expiry.
  4. `PositionScaler.mqh`: Independent per-trade TP multiples (`1:1`, `1:2`, `1:3`) and post-`T1` breakeven SL trailing in paper mode.
  5. Extended `RiskManager.mqh` & `PersistenceManager.mqh` (Phase 2 copies): Add `AllowOppositeOverlapOnly` mode, `MaxOpenPortfolioRiskMoney`, and extra CSV columns (`CrossoverBody`, `PrevCandleDir`, `ATR14`, `EMA50_SlopeN`, `M15_EMA50`, `H1_EMA50`).
- **Live Execution**: Remains **100% disabled (paper trading only)** throughout Phase 2 until multi-month out-of-sample tests validate net positive expectancy after realistic costs.
