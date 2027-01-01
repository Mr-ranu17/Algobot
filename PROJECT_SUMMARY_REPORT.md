# XAUUSD EMA50 Algorithmic Trading System — Complete Strategy & Research Summary

**Platform**: MetaTrader 5 (MQL5)  
**Instrument**: `XAUUSD` (Gold vs USD)  
**Execution Mode**: Internal Paper-Trading Engine (Phase 1 & Phase 2 — **zero real broker orders sent**)  
**Project Root**: `d:\algobot\`

---

## 1. Executive Summary

This project built and validated an automated **MQL5 Expert Advisor** for `XAUUSD` based on **completed-candle EMA 50 crossovers**, **3-trade opportunity groups**, **risk/reward management (`1:3` default)**, and **consecutive-loss circuit-breaker protection**.

Rather than deploying an untested signal to live capital, we executed two disciplined engineering phases:
1. **Phase 1 (`Experts/XAUUSD_EMA50_PaperEA.mq5`)**: Built a modular, crash-persistent paper-trading engine with full CSV audit trails (`opportunities.csv`, `trades.csv`, `events.csv`, `state.dat`), verified across live demo testing and Strategy Tester (`0` compile errors, `0` real orders, `0.0000` accounting reconciliation error).
2. **Phase 2 (`Phase2/Experts/XAUUSD_EMA50_Phase2EA.mq5`)**: Conducted independent statistical audits and **30+ controlled Strategy Tester experiments** across an 8-month In-Sample period (`2026.01.01–2026.08.31`), a 3.5-month Out-of-Sample period (`2026.09.01–2026.12.18`), and real-tick `Model=0` (`Every tick`) verification (`2026.11.18–2026.12.18`) with realistic `$7.00/lot` commission.

**Headline Result (Real-Tick `Model=0`, 1-Month Out-of-Sample `2026.11.18–2026.12.18`, `$7.00/lot` Commission)**:
- **Phase 1 Baseline (`M5`)**: `25.23%` win rate | `PF 1.041` | `+$74.16` net | `$683.85` max drawdown (`Net/DD = 0.11`)
- **Phase 2 Top `M5` Upgrade (`Body >= 0.50 + Pullback 25%`)**: `26.22%` win rate | `PF 1.112` | `+$213.48` net | `$387.00` max drawdown (`Net/DD = 0.55`, **2.9× profit, 43% lower drawdown**)
- **Phase 2 Top `M15` Upgrade (`Body >= 0.50 + Pullback 25%`)**: **`33.33%` win rate** | **`PF 1.173`** | **`+$224.70` net** | `$482.64` max drawdown (`Net/DD = 0.47`, **highest win rate & profit factor on real ticks**)

---

## 2. System Architecture & Core Rules

### 2.1 Core Signal Logic (No Look-Ahead)
- Uses MT5's built-in `iMA(_Symbol, Timeframe, 50, 0, MODE_EMA, PRICE_CLOSE)`.
- Evaluates strictly **completed candles** (`Bar 2` and `Bar 1`), once per newly closed candle—never `Bar 0`:
  - **BUY**: `Bar2.Close <= Bar2.EMA50` AND `Bar1.Close > Bar1.EMA50`
  - **SELL**: `Bar2.Close >= Bar2.EMA50` AND `Bar1.Close < Bar1.EMA50`

### 2.2 Three-Trade Opportunity Group & Risk Controls
- Every accepted signal opens **3 simulated trades** (`0.01` lot each by default = `0.03` lot per group; configurable via `LotSizePerTrade`).
- **Two Stop Loss Modes Tested**:
  1. **Dynamic Candle-Range SL (`SL_DYNAMIC_CANDLE_BUFFER`)**: Places SL beyond the crossover candle (`Low - DynamicBuffer` for BUY, `High + DynamicBuffer` for SELL), where `DynamicBuffer = DynamicBufferPercent% × (High - Low)` (`5%` best tested).
  2. **Fixed Price-Distance SL (`SL_FIXED_PRICE_DISTANCE`)**: Places SL at a fixed price distance from entry (e.g., `$1.00` or `$3.00`), scaling monetary risk linearly with lot size (`0.01` lot = `$1` SL / `$3` TP; `1.00` lot = `$100` SL / `$300` TP per trade).
- **Take Profit**: `RiskRewardRatio × RiskDistance` (`3.0` default = `1:3`).
- **Concurrency Control**: Configurable `MaxConcurrentGroups` (`1` = single active group only; `3` = up to 3 active groups simultaneously).
- **Consecutive-Loss Circuit Breaker**: Tracks net P/L at the opportunity-group level. After `3` consecutive losing groups, all **new** entries halt (`STOPPED`), while already-open trades continue running to SL or TP. A winning group resets the loss streak to `0`. State persists across terminal restarts (`state.dat`), requiring manual restart (`ResetConsecutiveLossStop = true`) to resume.

---

## 3. Strategies Tested & What Happened (Full Results)

### 3.1 Dynamic Buffer Sweep (Phase 1 `M5`, `2026.11.18–2026.12.18`, `$0` Comm, `Every tick`)
Sweeping `DynamicBufferPercent` from `5%` to `30%` (single-group mode, 7,023,613 ticks):
- **`5%`**: **`+$96.63`** (`25.23%` WR, `PF 1.053`, `$682.17` DD)
- `10%`: `-$353.67` | `15%`: `-$247.50` | `20%`: `-$505.41` | `25%`: `-$596.16` | `30%`: `-$539.40`
- **Conclusion**: Tight `5%` buffer outside the crossover candle outperformed wider `10%–30%` buffers.

### 3.2 Overlapping vs Non-Overlapping Opportunities (`M5`, `5%` Buffer, `2026.11.18–12.18`, `Every tick`, `$0` Comm)
- **Non-Overlapping (`1` group max)**: `107` accepted / `346` rejected | `25.23%` WR | `PF 1.053` | `+$96.63` net | `$682.17` max DD (`0.03` max lots).
- **Unlimited Overlapping**: `453` accepted | `26.27%` WR | `PF 1.106` | `+$655.68` net | `$1,077.93` max DD (`0.18` max lots, up to 6 simultaneous groups / `$341.58` open risk).
- **Critical Breakdown**: Inside the overlapping run, **repeated same-direction stacking (`237` trades) lost `-$54.84`**, whereas **standalone (`70` trades: `+$234.33`) and opposite-direction reversals (`146` trades: `+$476.19`) generated `+$710.52`**.

### 3.3 Phase 2 Single-Variable Experiments (8-Month In-Sample `2026.01.01–08.31`, `Model=1` 1-Min OHLC, `$7.00/lot` Comm)

| Strategy / Filter Tested | Accepted | WR% | PF | Net P/L ($) | Max DD ($) | Net/DD | Outcome |
|---|---:|---:|---:|---:|---:|---:|---|
| Control Baseline (`Exp 0`, `M5`, `5%` Dyn SL) | 1,252 | 24.36% | 1.056 | +1,389.78 | 1,777.41 | 0.78 | Baseline |
| `Exp 1`: Candle Range `$5–$35` | 1,140 | 25.09% | 1.027 | +631.02 | 1,406.79 | 0.45 | Hurt (capped runners) |
| `Exp 2a`: Fixed `ATR(14) >= $4.20` | 975 | 26.46% | 1.123 | +2,681.01 | 1,577.34 | 1.70 | Helped IS, failed OOS (`+$31.50`) |
| **`Exp 2b`: Candle `Body/Range >= 0.50`** | **1,089** | **23.97%** | **1.106** | **+2,365.83** | **1,213.59** | **1.95** | **Kept (cuts DD 32%)** |
| `Exp 2d`: Relative `ATR / SMA(ATR, 100) >= 0.90` | 801 | 24.84% | 0.999 | -19.11 | 2,286.99 | -0.01 | Rejected (lags session starts) |
| `Exp 3`: 10-Bar `EMA50` Slope Alignment | 930 | 23.12% | 0.922 | -1,186.02 | 2,092.35 | -0.57 | Rejected (enters too late) |
| `Exp 4`: `M15 EMA50` Alignment | 1,057 | 25.73% | 1.091 | +1,532.16 | 1,231.05 | 1.24 | Modest DD reduction |
| `Exp 5`: `H1 EMA50` Alignment | 1,087 | 25.02% | 1.025 | +453.06 | 1,891.35 | 0.24 | Rejected (too slow) |
| `Exp 6a`: `DynamicBufferPercent = 3%` | 1,304 | 25.00% | 1.106 | +2,629.59 | 1,693.71 | 1.55 | Stronger than `5%` in `M=1` |
| **`Exp 7a`: Pullback `25%` Retrace (`3` bars)** | **1,554** | **33.91%*** | **1.300*** | **+4,583.91*** | **926.19*** | **4.95*** | **Kept (verified on `Model=0` below)** |
| `Exp 7b`: Breakout Past Crossover Extreme | 854 | 22.48% | 0.989 | -262.44 | 1,587.60 | -0.17 | Rejected (worse R:R entry) |
| `Exp 8`: Scaled `1:1 / 1:2 / 1:3` + Post-TP1 BE | 1,747 | 49.00% | 0.994 | +27.72 | 1,217.97 | 0.02 | Rejected (BE chokes `1:3` winners) |

*\*Note: `Model=1` (`1-min OHLC`) overstated pullback win rates (`33.91%`) due to synthetic intra-bar ticks. Always rely on the `Model=0` (`Every tick`) results below.*

### 3.4 Real-Tick `Model=0` (`Every Tick`) Validation (`2026.11.18–2026.12.18`)

#### A. Dynamic Candle-Range SL (`5%` Buffer, `$7.00/lot` Commission, `1:3` R:R)
| Configuration | TF | Max Groups | Acc | W / L | WR% | PF | Net P/L ($) | Max DD ($) | Net/DD |
|---|---|---:|---:|---|---:|---:|---:|---:|---:|
| Baseline (`Exp 0`) | M5 | 1 | 107 | 27 / 80 | 25.23% | 1.041 | +74.16 | 683.85 | 0.11 |
| `Pullback 25%` | M5 | 1 | 194 | 50 / 144 | 25.77% | 1.102 | +214.08 | 377.58 | 0.57 |
| **`Body >= 0.50 + Pullback 25%`** | **M5** | **1** | **164** | **43 / 121** | **26.22%** | **1.112** | **+213.48** | **387.00** | **0.55** |
| `ATR>=4.20 + Body>=0.50 + PB 25%` | M5 | 1 | 115 | 30 / 85 | 26.09% | 1.154 | +236.85 | 319.98 | 0.74 *(note: fixed ATR drifted on OOS)* |
| `RelATR 0.90 + Body>=0.50 + PB 25%` | M5 | 1 | 95 | 21 / 74 | 22.11% | 0.933 | -93.90 | 501.42 | -0.19 |
| London/NY `10–21h` + `Body>=0.50 + PB 25%` | M5 | 1 | 100 | 22 / 78 | 22.00% | 0.790 | -221.85 | 463.53 | -0.48 |
| London/NY `10–21h` + `Body>=0.50 + PB 25%` | M5 | 3 | 159 | 35 / 124 | 22.01% | 0.852 | -235.95 | 425.49 | -0.55 |
| `M15` Baseline (`5%` dynamic SL) | M15 | 1 | 37 | 11 / 26 | 29.73% | 0.928 | -84.06 | 666.36 | -0.13 |
| **`M15 + Body >= 0.50 + Pullback 25%`** | **M15** | **1** | **60** | **20 / 40** | **33.33%** | **1.173** | **+224.70** | **482.64** | **0.47** |

#### B. Fixed Dollar-Distance SL (`$0` Commission, `MaxConcurrentGroups = 3`, `0.01` Lot)
| Fixed-SL Variant (`Model=0`) | Acc | W / L | WR% | PF | Net P/L ($) | Max DD ($) | Notes |
|---|---:|---|---:|---:|---:|---:|---|
| `$1.00` SL / `$3.00` TP (`1:3`) | 453 | 107 / 346 | 23.62% | 0.928 | -75.00 | 157.32 | Stopped out in 2–16s by M5 noise |
| `$1.00` SL + `Body>=0.50 + PB 25%` | 325 | 63 / 262 | 19.38% | 0.721 | -219.00 | 228.00 | `$0.25` pullback too tight for `$1` SL |
| `$3.00` SL / `$9.00` TP (`1:3`) | 449 | 110 / 339 | 24.50% | 0.973 | -81.00 | 528.21 | Fixed SL ignores candle structure |
| `$3.00` SL / `$4.50` TP (`1:1.5`) | 451 | 174 / 277 | **38.58%** | 0.942 | -144.00 | 266.76 | Higher WR, worse net P/L |
| `$3.00` SL Scaled `1:1 / 1:2 / 1:3` (no BE) | 449 | 143 / 306 | 31.85% | 0.936 | -150.00 | 365.07 | — |
| `$3.00` SL (`1:2`) + `M15` + `Body>=0.50` | 147 | 45 / 102 | 30.61% | 0.882 | -108.00 | 213.39 | — |

#### C. Multi-Lot Scaling Verification (`FixedSL = $1.00 / TP = $3.00`, `MaxConcurrentGroups = 3`, `Model=0`)
- `0.01` lot (1m): `-$75.00` / `$157.32` DD → `0.05` lot (1m): **`-$375.00` / `$786.60` DD** (exact `5×`)
- `0.02` lot (2d): `+$18.00` / `$19.14` DD → `0.10` lot (2d): **`+$90.00` / `$95.70` DD** (`5×`) → `1.00` lot (2d): **`+$900.00` / `$957.00` DD** (`10×`)

---

## 4. Key Takeaways for Stakeholders

1. **Software Readiness**: The paper-trading architecture (EMA 50 signal detection, 3-trade groups, dynamic & fixed SL/TP, group risk cap, 3-loss circuit breaker, CSV audit logs, and restart persistence) is fully engineered, compiled (`0` errors), and reconciled (`$0.0000` error).
2. **What Works Best Quantitatively**:
   - **Structural Candle-Range SL (`5%` buffer)** decisively beats fixed `$1` or `$3` SLs on `XAUUSD`.
   - **`Body/Range >= 0.50` + `Pullback 25%`** is the strongest generalizable edge discovered: it improved `M5` real-tick profit nearly **3×** (`+$74.16` → `+$213.48`, `DD` cut `43%`) and achieved **`33.33%` win rate / `PF 1.173` / `+$224.70` on `M15`** even after `$7/lot` commission.
3. **What Failed (Proven by Data)**:
   - Fixed `$1` / `$3` SLs (`-$75` to `-$219`), 10-bar EMA slope (`-$1,186`), H1 EMA filter (`+$453` vs `+$1,389`), Relative ATR (`-$93.90`), London/NY `10–21h` filter (`-$221.85`), and `1:1` breakeven scaling (`49%` WR but `+$27.72` net).
4. **Honest Status Before Live Capital (Phase 3)**:
   - The `70%` win-rate expectation is **not mathematically compatible with `1:3` R:R** on an EMA 50 crossover (`25%` is breakeven; `33.33%` on `M15` at `1:3` is already strongly profitable).
   - Before deploying real money (Phase 3), the leading **`M15 + Dynamic Candle SL (5%) + Body>=0.50 + Pullback 25%`** setup should be verified across **6–12 months of `Model=0` (`Every tick`)** data and forward-tested on a live **Demo account** for 2–4 weeks.
