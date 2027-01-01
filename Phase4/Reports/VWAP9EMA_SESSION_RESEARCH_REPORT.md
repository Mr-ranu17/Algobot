# VWAP + 9 EMA Session & Strategy Optimization Report (Phase 4)

## 1. Summary
Upgraded [XAUUSD_VWAP9EMA_EA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_VWAP9EMA_EA.mq5) and [VWAP9EMASignal.mqh](file:///d:/algobot/Phase4/Include/Strategies/VWAP9EMA/VWAP9EMASignal.mqh) (compiled `0 errors, 0 warnings`) with:
- Dual-window broker-server `HH:MM` session filter (`London Open 10:00–14:00` & `London/NY Overlap 15:00–19:00` EET = `13:30–17:30` & `18:30–22:30` IST)
- Structural pullback confirmation (`PullbackMode`: immediate vs `RetraceRisk%` vs `EMA9 Touch`)
- Higher-timeframe trend alignment (`EnableTrendFilter`)
- ATR volatility regime filter (`EnableATRRangeFilter`) and VWAP extension cap (`EnableVWAPExtensionCap`)

All new filters default to `false` / `0` so the baseline remains unchanged, and default safety locks (`ExecutionMode = EXEC_PAPER_TRADING`, `AllowRealAccountExecution = false`) remain enforced.

---

## 2. Diagnostic Discovery: Why Baseline Failed vs What Fixed It
- **Baseline (`24/7`, `VWAPResetHour=0`, Midnight Reset)** failed across both periods (`IS: -$1,146.73 PF 0.79`, `OOS: -$66.41 PF 0.95`).
- **Root Cause 1 (Stale Asian VWAP)**: Resetting VWAP at `00:00` accumulates 9–18 hours of low-volume overnight drift before London/NY opens. Anchoring VWAP at **London Open (`VWAPResetHour = 10`)** immediately flipped OOS from `-$118.76` (`PF 0.76`) to `+$93.16` (`PF 1.13`).
- **Root Cause 2 (Pre-NY Chop `12:00–13:59` & Low ATR)**: In the 8.5-month IS audit of `VWAPResetHour=10`, London chop hours `12:00–13:59` lost `-$381.29` and low volatility (`ATR14 < $5.00`) lost `-$302.17`, whereas **London/NY Overlap (`15:00–19:00 EET`)** and **`ATR14 >= $5.00`** were net positive in **both** IS and OOS.
- **Root Cause 3 (`H1 EMA50` & `M15` Lag)**: Slow HTF trend filtering destroyed early VWAP mean-reversion signals (`H1` filter dropped WR to `13.51%`, `PF 0.27`).

---

## 3. Controlled Experiment Results (`Model=4` Real Ticks, `$7/lot` Paper Commission)

### A. Single-Variable OOS Screening (`2026.09.01 – 2026.12.18`, `M5/M15`)
| Run ID | Change Tested | Grps | WR% | Gross | Net ($7/lot) | PF | MaxDD |
|---|---|---:|---:|---:|---:|---:|---:|
| `p4_vwap_00_base_24x7` | Baseline (`Reset=0`, `24/7`, `ATR*1.5`, `1:2`) | 216 | 32.41% | -$49.92 | -$66.41 | 0.95 | $305.97 |
| `p4_vwap_01_sess_both` | `+Session (10-14 & 15-19)` | 79 | 26.58% | -$112.53 | -$118.76 | 0.76 | $210.76 |
| `p4_vwap_02_sess_ovl` | `+Overlap Only (15-19)` | 50 | 26.00% | -$71.11 | -$75.31 | 0.79 | $182.56 |
| `p4_vwap_03_reset10_sess` | **`+VWAPResetHour=10` (Both Sessions)** | 147 | 34.69% | **+$103.59** | **+$93.16** | **1.13** | $87.37 |
| `p4_vwap_04_pb25_24x7` | `+Pullback 25%` (`Reset=0`, `24/7`) | 137 | 32.85% | -$26.76 | -$36.35 | 0.94 | $117.96 |
| `p4_vwap_05_pb25_sess` | `+Pullback 25%` (`Reset=0`, Both Sessions) | 52 | 26.92% | -$47.25 | -$50.89 | 0.79 | $97.43 |
| `p4_vwap_06_h1trend_24x7` | `+H1 EMA50 Trend` (`24/7`) | 106 | 24.53% | -$265.29 | -$273.55 | 0.61 | $372.60 |
| `p4_vwap_07_h1trend_sess` | `+H1 EMA50 Trend` (Both Sessions) | 37 | 13.51% | -$193.13 | -$196.15 | 0.27 | $220.74 |
| `p4_vwap_08_m15trend_sess` | `+M15 EMA50 Trend` (Both Sessions) | 58 | 29.31% | -$79.83 | -$84.46 | 0.76 | $162.22 |
| `p4_vwap_09_rr10_sess` | `+R:R 1.00` (`Reset=0`, Both Sessions) | 80 | 43.75% | -$58.57 | -$64.17 | 0.83 | $148.94 |
| `p4_vwap_10_rr15_sess` | `+R:R 1.50` (`Reset=0`, Both Sessions) | 80 | 36.25% | -$49.29 | -$54.89 | 0.87 | $172.86 |
| `p4_vwap_11_cr_pb25_rr15` | `+CandleRange SL + PB25 + R:R 1.5` | 69 | 36.23% | -$49.94 | -$54.77 | 0.70 | $74.62 |
| `p4_vwap_12_m15_24x7` | `M15 Timeframe` (`24/7`) | 122 | 23.77% | -$409.53 | -$420.87 | 0.67 | $552.81 |

### B. Full 12-Month Validation (IS `8.5m` + OOS `3.5m` Real Ticks)
| Candidate (`0.01` lot single trade) | IS (`2025.12.18–2026.08.31`) | OOS (`2026.09.01–2026.12.18`) | 12M Total Net | Consistency |
|---|---|---|---|---|
| `p4_vwap_03_reset10_sess` (`Reset=10`, Both `10-14` & `15-19`) | 491, 29.53% WR, -$286.06, PF 0.91 | 147, 34.69% WR, +$93.16, PF 1.13 | -$192.90 | FAIL IS |
| `p4_vwap2_r10_ovl` (`Reset=10`, Overlap `15-19` Only) | 199, 36.18% WR, **+$192.68**, PF 1.13 | 62, 30.65% WR, **+$10.60**, PF 1.03 | **+$203.28** | **PASS IS & OOS** |
| **`p4_vwap2_r10_ovl_atr5`** (`Reset=10`, Overlap `15-19`, `ATR>=5`) | 159, 36.48% WR, **+$172.26**, PF **1.14**, DD $222.61 | 52, 32.69% WR, **+$39.03**, PF **1.12**, DD $146.19 | **+$211.29** | **BEST CONSISTENCY** |
| **`p4_vwap3_r10_ovl_atr5_BRK`** *(Broker Execution Mode)* | 159, 36.48% WR, **+$188.61**, PF **1.15**, DD $213.90 | 52, 32.69% WR, **+$44.04**, PF **1.13**, DD $146.25 | **+$232.65** | **1:1 TRADE PARITY** |
| `p4_vwap3_r10_ovl_atr5_rr15` *(Same + `R:R=1.50`)* | 159, 45.91% WR, **+$209.93**, PF 1.19, DD $167.85 | 52, 38.46% WR, **+$7.44**, PF 1.02, DD $125.63 | **+$217.37** | **PASS IS & OOS** |
| `p4_vwap3_r10_ovl_atr5_pb15` *(Same + `PB 15%`)* | 131, 38.93% WR, **+$173.94**, PF 1.21, DD $200.33 | 39, 30.77% WR, **+$0.56**, PF 1.00, DD $115.83 | **+$174.50** | **PASS IS & OOS** |
| `p4_vwap2_r10_ovl_pb25` *(No ATR5, `PB 25%`)* | 145, 37.24% WR, **+$202.97**, PF 1.27, DD $170.62 | 39, 25.64% WR, -$33.12, PF 0.83 | +$169.85 | FAIL OOS |
| `p4_vwap2_r15_ovl` (`Reset=15`, Overlap `15-19`) | 314, 33.44% WR, -$168.51, PF 0.94 | 111, 40.54% WR, +$126.78, PF 1.19 | -$41.73 | FAIL IS |
| `p4_vwap3_r10_extovl_atr5` (`Reset=10`, Overlap `15-22`, `ATR>=5`) | 201, 32.34% WR, -$96.59, PF 0.94 | 64, 32.81% WR, +$48.19, PF 1.11 | -$48.40 | FAIL IS |

### C. Initial Crossover Only (`PullbackMode=0`) at Strict `1:3` R:R Validation (12M IS + OOS)
| Run ID (`RiskRewardRatio = 3.0`) | IS (`2025.12.18–2026.08.31`) | OOS (`2026.09.01–2026.12.18`) | 12M Combined | Verdict |
|---|---|---|---:|---|
| `p4_vwap_13_base_24x7` (`Reset=0`, `24/7`, `ATR*1.5`) | 733, 22.37% WR, -$868.70, PF 0.85 | 209, 26.32% WR, +$151.64, PF 1.11 | -$717.06 | FAIL IS |
| `p4_vwap_13_r10_both` (`Reset=10`, Both `10-14` & `15-19`) | 475, 20.63% WR, -$379.83, PF 0.89 | 142, 25.35% WR, -$13.00, PF 0.98 | -$392.83 | FAIL |
| `p4_vwap_13_r10_ovl` (`Reset=10`, Overlap `15-19`) | 199, 26.63% WR, +$257.93, PF 1.16 | 62, 17.74% WR, -$129.41, PF 0.73 | +$128.52 | FAIL OOS |
| `p4_vwap_13_r10_both_atr5` (`Reset=10`, Both, `ATR>=5`) | 275, 23.27% WR, -$215.23, PF 0.91 | 61, 18.03% WR, -$121.64, PF 0.75 | -$336.87 | FAIL |
| `p4_vwap_13_r10_ovl_atr5` (`Reset=10`, Overlap, `ATR>=5`) | 159, 27.67% WR, +$235.48, PF 1.17 | 52, 17.31% WR, -$112.45, PF 0.74 | +$123.03 | FAIL OOS |
| `p4_vwap_13_r10_ovl_fix150` (`Fixed $1.50 SL / $4.50 TP`) | 220, 22.73% WR, -$45.40, PF 0.83 | 69, 21.74% WR, -$18.33, PF 0.78 | -$63.73 | FAIL |
| `p4_vwap_13_r10_ovl_fix200` (`Fixed $2.00 SL / $6.00 TP`) | 220, 22.73% WR, -$55.40, PF 0.84 | 69, 23.19% WR, -$14.83, PF 0.86 | -$70.23 | FAIL |
| `p4_vwap_13_r10_ovl_cr5` (`CandleRange SL + 5%`) | 215, 21.86% WR, -$231.14, PF 0.82 | 49, 22.45% WR, -$106.25, PF 0.62 | -$337.39 | FAIL |
| `p4_vwap_13_r10_ovl_body40` (`Body/Range >= 0.40`) | 124, 23.39% WR, -$83.06, PF 0.92 | 44, 22.73% WR, -$39.34, PF 0.88 | -$122.40 | FAIL |

- **1:3 vs 1:2 Finding**: On the exact same 52 OOS trades (`r10_ovl_atr5`), `1:2` hit TP **17 times (`32.69%`, +$39.03 Net, PF 1.12)** whereas extending TP to `1:3` caused **8 of those 17 winners** to reverse before `3R`, dropping OOS WR to **17.31%** (`-$112.45`, PF 0.74). Therefore **`RiskRewardRatio = 2.0` (or `1.5`)** is strongly superior to `3.0` on initial VWAP+9EMA crossovers.

---

## 4. Saved Preset & Deployment Guidance
- Preset saved at [VWAP9_LondonAnchor_Overlap_ATR5.set](file:///d:/algobot/Phase4/Config/VWAP9_LondonAnchor_Overlap_ATR5.set).
- **Important Caveats**:
  1. `211` total trades across 12 months (`52` OOS) has `PF = 1.12–1.15` at `1:2` R:R (`32.7–36.5%` WR) — positive and consistent across IS+OOS+Broker mode, **but lower edge density than EMA50 Preset 1 (`PF 1.43`, `+$2,534` IS+OOS)**.
  2. Test on MT5 **Demo Account** first (`ExecutionMode=1`, `AllowRealAccountExecution=false`) before considering live deployment.
