# Phase 2 — Controlled Experiment Results & Validation Report

**Phase 2 EA**: `d:\algobot\Phase2\Experts\XAUUSD_EMA50_Phase2EA.mq5` (`0 errors, 0 warnings`)  
**Phase 1 Preserved Untouched**: `d:\algobot\Experts\`, `d:\algobot\Include\`, `d:\algobot\Phase2_Research\baseline_snapshot\`  
**Strict Single-Group Rule Enforced**: At most **1 active opportunity group** at any time; BUY and SELL never open together.  
**Cost Model**: `$7.00` round-trip commission per `1.00` lot across all Phase 2 tests (`MaximumConsecutiveLosingGroups = 1000` to measure full-sample statistics).

---

## 1. In-Sample Single-Variable Experiments (`2026.01.01–2026.08.31`, `Model=1` Screening)

| Experiment | Accepted | W / L | Win Rate | Profit Factor | Net P/L ($) | Expectancy ($/Grp) | Max DD ($) | Net / DD | Max Streak | Verdict |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---|
| `exp0_baseline_is` (Control) | 1252 | 305 / 947 | 24.36% | 1.056 | 1389.78 | 1.11 | 1777.41 | 0.78 | 24 | Baseline |
| `exp1_range_5_35` | 1140 | 286 / 854 | 25.09% | 1.027 | 631.02 | 0.55 | 1406.79 | 0.45 | 20 | Reject |
| `exp2a_atr_min4_2` | 975 | 258 / 717 | 26.46% | 1.123 | 2681.01 | 2.75 | 1577.34 | 1.70 | 24 | Keep (IS), check OOS |
| `exp2b_body_0_50` | 1089 | 261 / 828 | 23.97% | 1.106 | 2365.83 | 2.17 | 1213.59 | 1.95 | 22 | Keep |
| `exp3_ema_slope10` | 930 | 215 / 715 | 23.12% | 0.922 | -1186.02 | -1.28 | 2092.35 | -0.57 | 22 | Reject |
| `exp4_m15_ema50` | 1057 | 272 / 785 | 25.73% | 1.091 | 1532.16 | 1.45 | 1231.05 | 1.24 | 15 | Neutral/Small gain |
| `exp5_h1_ema50` | 1087 | 272 / 815 | 25.02% | 1.025 | 453.06 | 0.42 | 1891.35 | 0.24 | 22 | Reject |
| `exp6a_buf_3pct` | 1304 | 326 / 978 | 25.00% | 1.106 | 2629.59 | 2.02 | 1693.71 | 1.55 | 24 | Keep |
| `exp6b_buf_10pct` | 1140 | 279 / 861 | 24.47% | 1.098 | 2347.23 | 2.06 | 1953.96 | 1.20 | 17 | Higher DD |
| `exp7a_pb_retrace25` | 1554 | 527 / 1027 | 33.91% | 1.300 | 4583.91 | 2.95 | 926.19 | 4.95 | 16 | Keep (verify on M0) |
| `is_exp7c_pb40` | 1530 | 553 / 977 | 36.14% | 1.265 | 2871.09 | 1.88 | 761.61 | 3.77 | 11 | Keep |
| `exp7b_pb_breakout` | 854 | 192 / 662 | 22.48% | 0.989 | -262.44 | -0.31 | 1587.60 | -0.17 | 20 | Reject |
| `exp8_scaled_be` (`1:1/1:2/1:3 + BE`) | 1747 | 856 / 891 | **49.00%** | **0.994** | **27.72** | **0.02** | 1217.97 | 0.02 | 11 | Reject (destroys expectancy) |
| `is_combo_atr_body_pb25` | 921 | 308 / 613 | 33.44% | 1.388 | 4429.23 | 4.81 | 620.91 | 7.13 | 15 | Strongest IS combo |

---

## 2. Out-of-Sample Holdout (`2026.09.01–2026.12.18`, `Model=1`)

| Experiment | Accepted | W / L | Win Rate | Profit Factor | Net P/L ($) | Expectancy ($/Grp) | Max DD ($) | Net / DD | Max Streak |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|
| `oos_exp0_baseline` | 412 | 99 / 313 | 24.03% | 1.037 | 219.30 | 0.53 | 1140.42 | 0.19 | 24 |
| `oos_exp2a_atr4_2` | 225 | 49 / 176 | 21.78% | 1.007 | 31.50 | 0.14 | 1267.32 | 0.02 | 16 |
| `oos_exp2b_body0_50` | 364 | 93 / 271 | 25.55% | 1.030 | 168.93 | 0.46 | 1265.40 | 0.13 | 13 |
| `oos_exp7a_pb25` | 721 | 228 / 493 | 31.62% | 1.227 | 1273.98 | 1.77 | 407.67 | 3.13 | 13 |
| `oos_combo_atr_body_pb25` | 335 | 103 / 232 | 30.75% | 1.223 | 776.91 | 2.32 | 423.00 | 1.84 | 21 |

---

## 3. True Tick Verification (`2026.11.18–2026.12.18`, `Model=0 Every Tick`, `$7.00/lot` Commission)

Testing on `Model=0` (`Every tick`) uncovered an important `1 minute OHLC` (`Model=1`) bias on pullback entries (`31.6%–33.9%` WR in `Model=1` vs true `25.8%–26.1%` WR in `Model=0`), while confirming that **Pullback 25% + Body/ATR quality filtering still decisively outperforms the baseline on real ticks**:

| Experiment (`Model=0` Every Tick) | Accepted | W / L | Win Rate | Profit Factor | Net P/L ($) | Expectancy ($/Grp) | Max DD ($) | Net / DD | Max Streak |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|
| `m0_1m_baseline` (`Exp 0`) | 107 | 27 / 80 | 25.23% | 1.041 | 74.16 | 0.69 | 683.85 | 0.11 | 13 |
| `m0_1m_pb25` (`Exp 7a`) | 194 | 50 / 144 | 25.77% | 1.102 | 214.08 | 1.10 | 377.58 | 0.57 | 13 |
| `m0_1m_combo_atr_body_pb25` | 115 | 30 / 85 | **26.09%** | **1.154** | **236.85** | **2.06** | **319.98** | **0.74** | 13 |

---

## 4. Key Architectural Conclusions

1. **Pullback `25%` Retrace Works on Real Ticks (`+219%` Net Profit, `-53%` Max DD in Combo)**: Waiting up to `3` M5 bars for a `25%` pullback improves entry price and tightens SL-to-entry distance, tripling per-group expectancy (`$0.69` → `$2.06`) and cutting real-tick drawdown in half (`$683.85` → `$319.98`).
2. **Early Breakeven / `1:1` Scaling (`Exp 8`) Fails**: Boosting win rate to `49.00%` by moving remaining trades to breakeven after `1:1` cuts off `1:3` runners and reduces net profit to `$27.72` (`PF 0.994`) over 8 months.
3. **Fixed-Dollar ATR Thresholds Drift Out-of-Sample**: `MinATRPrice = 4.20` boosted In-Sample (`+$2,681.01`) but degraded Out-of-Sample (`+$31.50`) as XAUUSD volatility regime changed. If retained, ATR filtering should use a **relative/percentage ATR** (`ATR / Price` or `ATR > SMA(ATR)`), not a fixed dollar amount.
4. **Still Not Ready for Phase 3 Live Execution**: On real ticks (`Model=0`), `PF 1.154` and `Max Streak = 13` show meaningful progress over Phase 1 (`PF 1.041`), but a thin `1.15` profit factor and 13-loss chop streaks require further regime/session refinement and a full multi-month `Model=0` validation before Phase 3 live capital.

---

## 5. Relative ATR Filter Evaluation (`ATR14 / SMA(ATR14, 100)`)

Added scale-invariant Relative ATR filtering (`EnableRelativeATRFilter`, `ATRBaselineBars=100`, `MinRelativeATRRatio`) in `Phase2\Include\VolatilityFilter.mqh` and `XAUUSD_EMA50_Phase2EA.mq5` (`0 errors, 0 warnings`), and tested standalone + combined across IS, OOS, and `Model=0` (`Every tick`):

| Experiment | Window & Model | Accepted | Win Rate | Profit Factor | Net P/L ($) | Max DD ($) | Net / DD |
|---|---|---:|---:|---:|---:|---:|---:|
| `is_relatr_0_90` | IS `01.01–08.31` (`M=1`) | 801 | 24.84% | 0.999 | -19.11 | 2286.99 | -0.01 |
| `is_relatr_1_00` | IS `01.01–08.31` (`M=1`) | 628 | 25.64% | 0.993 | -111.84 | 2927.13 | -0.04 |
| `is_combo_relatr090_body_pb25` | IS `01.01–08.31` (`M=1`) | 706 | 33.00% | 1.282 | +2587.11 | 657.15 | 3.94 |
| `oos_relatr_0_90` | OOS `09.01–12.18` (`M=1`) | 250 | 23.20% | 1.029 | +132.18 | 1068.60 | 0.12 |
| `oos_relatr_1_00` | OOS `09.01–12.18` (`M=1`) | 232 | 22.41% | 1.068 | +283.83 | 1042.29 | 0.27 |
| `oos_combo_relatr090_body_pb25` | OOS `09.01–12.18` (`M=1`) | 356 | 30.06% | 1.126 | +452.46 | 409.83 | 1.10 |
| `m0_1m_body_pb25` (Control Combo) | OOS `11.18–12.18` (**`M=0` Tick**) | 164 | 26.22% | 1.112 | **+213.48** | **387.00** | **0.55** |
| `m0_1m_relatr090_body_pb25` | OOS `11.18–12.18` (**`M=0` Tick**) | 95 | 22.11% | 0.933 | **-93.90** | **501.42** | **-0.19** |

**Diagnosis**: `ATR14 / SMA(ATR14, 100) >= 0.90` should remain **OFF (`false`)**. Because an 8.3-hour ATR moving average lags session transitions, it blocks early London/NY breakouts right after quiet Asian hours while allowing late post-spike chop trades. `Body/Range >= 0.50 + Pullback 25%` (`m0_1m_body_pb25`, `+$213.48`, `PF 1.112`, `DD $387.00`) outperformed it decisively on real ticks.

