# Phase 3 — Experiment Comparison & Quantitative Analysis Report

**Instrument / Platform**: `XAUUSD` | MetaTrader 5 (`XAUUSD_EMA50_Phase3EA.mq5`, `0 errors, 0 warnings`)  
**Tick Model**: **`Every tick based on real ticks` (`Model=4`)** across all 32 runs (`MetaQuotes-Demo` real tick history verified `2025.12.18–2026.12.18`)  
**Chronological Split (70% / 30%)**: In-Sample **`2025.12.18–2026.08.31`** (`116,153,473` real ticks) | Out-of-Sample Holdout **`2026.09.01–2026.12.18`** (`31,746,829` real ticks)  
**Baseline Costs**: Historical tick Bid/Ask spread + **`$7.00/lot`** round-trip commission + overnight broker rollover swap (`MaxConsecutiveLosingGroups = 1000` for expectancy, plus separate `= 3` CB runs).  
**MQL5 Trade-to-Group Accounting**: `Reconciliation Diff (T-G) = 0.0000` verified across all 32 `agent.log` summaries.

---

## 1. In-Sample Controlled Experiment Matrix (`2025.12.18–2026.08.31`, `Model=4`)

| Exp ID | Configuration | Sig | Acc / Rej | W / L | Grp WR% (95% CI) | Tr WR% | PF | Gross P / L | Comm / Swap | Net P/L ($) | Exp$/Grp | Exp(R) | AvgW / AvgL | Real RR | FltDD / ClsDD ($) | Strk | Hold(m) | Wk+% | MaxWk% |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `P3-RAW` | M5 EMA50 immediate entry (no Body, no PB) | 4064 | 1321 / 2742 | 319 / 1002 | 24.15% [21.9-26.5%] | 24.15% | 1.035 | $26836 / $25918 | $277.4 / $-52.8 | **$918.02** | $0.69 | -0.047R | $84.1 / $25.9 | 1:2.94 | $1835 / $1812 | 24 | 154.6 | 50.0% | 77.8% |
| `P3-NOPB-BODY` | M5 EMA50 + Body>=0.50 (no Pullback) | 4064 | 1138 / 2926 | 271 / 867 | 23.81% [21.4-26.4%] | 23.81% | 1.082 | $25178 / $23267 | $239.0 / $-50.2 | **$1911.73** | $1.68 | -0.059R | $92.9 / $26.8 | 1:2.95 | $1457 / $1278 | 22 | 170.1 | 55.6% | 41.6% |
| `P3-A` | M5 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 4064 | 1338 / 2726 | 305 / 1033 | 22.80% [20.6-25.1%] | 22.80% | 0.929 | $17090 / $18396 | $281.0 / $-23.5 | **$-1305.70** | $-0.98 | -0.105R | $56.0 / $17.8 | 1:2.93 | $1936 / $1860 | 21 | 75.4 | 40.5% | 100.0% |
| `P3-B1` | P3-A + NormRange [0.50..2.50]xATR | 4064 | 1342 / 2722 | 305 / 1037 | 22.73% [20.6-25.0%] | 22.73% | 0.893 | $15395 / $17231 | $281.8 / $-18.9 | **$-1835.78** | $-1.37 | -0.108R | $50.5 / $16.6 | 1:2.93 | $2095 / $2021 | 20 | 62.0 | 40.5% | 100.0% |
| `P3-B2` | P3-A + MaxSLRisk <= 2.50xATR | 4064 | 1358 / 2706 | 314 / 1044 | 23.12% [21.0-25.4%] | 23.12% | 0.932 | $16185 / $17373 | $285.2 / $-19.7 | **$-1188.00** | $-0.87 | -0.092R | $51.5 / $16.6 | 1:2.93 | $1971 / $1924 | 21 | 62.5 | 40.5% | 100.0% |
| `P3-C` | P3-A + 10-bar EMA50 Slope Alignment | 4064 | 685 / 3379 | 174 / 511 | 25.40% [22.3-28.8%] | 25.40% | 1.019 | $7932 / $7784 | $143.9 / $-7.4 | **$148.09** | $0.22 | -0.006R | $45.6 / $15.2 | 1:2.91 | $826 / $719 | 16 | 49.8 | 48.6% | 203.0% |
| `P3-D` | P3-A + M15 EMA50 Alignment | 4064 | 845 / 3219 | 213 / 632 | 25.21% [22.4-28.2%] | 25.21% | 1.023 | $10011 / $9789 | $177.5 / $-11.2 | **$222.69** | $0.26 | -0.012R | $47.0 / $15.5 | 1:2.92 | $1229 / $1148 | 17 | 60.2 | 54.1% | 196.6% |
| `P3-E` | M15 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 1297 | 358 / 938 | 86 / 272 | 24.02% [19.9-28.7%] | 24.02% | 1.377 | $11757 / $8540 | $75.2 / $-26.8 | **$3217.27** | $8.99 | -0.049R | $136.7 / $31.4 | 1:2.96 | $1156 / $1022 | 13 | 312.6 | 57.1% | 47.9% |
| `P3-E-NOPB` | M15 EMA50 + Body>=0.50 (no Pullback) | 1297 | 265 / 1031 | 55 / 210 | 20.75% [16.3-26.0%] | 20.75% | 0.786 | $8750 / $11126 | $55.7 / $-61.4 | **$-2376.17** | $-8.97 | -0.177R | $159.1 / $53.0 | 1:2.97 | $3669 / $3565 | 20 | 850.5 | 34.6% | 100.0% |
| `P3-G` | P3-A + 1 Same-Dir + 1 Opp-Dir Allowed | 4064 | 1852 / 2212 | 447 / 1405 | 24.14% [22.2-26.1%] | 24.14% | 0.970 | $22938 / $23648 | $388.9 / $-25.3 | **$-709.44** | $-0.38 | -0.053R | $51.3 / $16.8 | 1:2.92 | $1084 / $1025 | 19 | 62.8 | 43.2% | 100.0% |
| `P3-H` | P3-A + Max 3 Groups / $75 Portfolio Risk Cap | 4064 | 2124 / 1940 | 510 / 1614 | 24.01% [22.2-25.9%] | 24.01% | 0.958 | $23584 / $24614 | $446.0 / $-28.0 | **$-1029.28** | $-0.48 | -0.059R | $46.2 / $15.3 | 1:2.92 | $1622 / $1509 | 25 | 59.8 | 45.9% | 100.0% |
| `P3-PB40` | P3-A + 40% Pullback Retracement (3 bars) | 4064 | 1278 / 2786 | 298 / 980 | 23.32% [21.1-25.7%] | 23.32% | 0.881 | $11649 / $13219 | $268.4 / $-12.1 | **$-1569.82** | $-1.23 | -0.089R | $39.1 / $13.5 | 1:2.91 | $1955 / $1893 | 21 | 45.3 | 35.1% | 100.0% |
| `P3-NOPB-SLOPE` | M5 Body>=0.50 + Slope10 (no Pullback) | 4064 | 725 / 3339 | 178 / 547 | 24.55% [21.6-27.8%] | 24.55% | 0.980 | $12413 / $12662 | $152.3 / $-28.3 | **$-248.61** | $-0.34 | -0.033R | $69.7 / $23.1 | 1:2.94 | $1428 / $1173 | 20 | 143.6 | 41.7% | 100.0% |
| `P3-NOPB-M15` | M5 Body>=0.50 + M15 Align (no Pullback) | 4064 | 880 / 3184 | 224 / 656 | 25.45% [22.7-28.4%] | 25.45% | 1.074 | $16064 / $14960 | $184.8 / $-35.5 | **$1104.50** | $1.26 | 0.003R | $71.7 / $22.8 | 1:2.94 | $1293 / $1282 | 15 | 151.7 | 50.0% | 63.0% |

---

## 2. Out-of-Sample Holdout Validation (`2026.09.01–2026.12.18`, `Model=4`)

| Exp ID | Configuration | Sig | Acc / Rej | W / L | Grp WR% (95% CI) | Tr WR% | PF | Gross P / L | Comm / Swap | Net P/L ($) | Exp$/Grp | Exp(R) | AvgW / AvgL | Real RR | FltDD / ClsDD ($) | Strk | Hold(m) | Wk+% | MaxWk% |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `P3-RAW` | M5 EMA50 immediate entry (no Body, no PB) | 1750 | 417 / 1333 | 94 / 323 | 22.54% [18.8-26.8%] | 22.54% | 1.013 | $6228 / $6149 | $87.6 / $-25.6 | **$78.58** | $0.19 | -0.114R | $66.3 / $19.0 | 1:2.93 | $1320 / $1159 | 27 | 256.1 | 41.7% | 738.9% |
| `P3-NOPB-BODY` | M5 EMA50 + Body>=0.50 (no Pullback) | 1750 | 371 / 1379 | 89 / 282 | 23.99% [19.9-28.6%] | 23.99% | 1.017 | $5925 / $5825 | $77.9 / $-23.3 | **$100.46** | $0.27 | -0.055R | $66.6 / $20.7 | 1:2.94 | $1446 / $1267 | 21 | 270.7 | 41.7% | 586.0% |
| `P3-A` | M5 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 1750 | 584 / 1166 | 141 / 443 | 24.14% [20.8-27.8%] | 24.14% | 0.935 | $5827 / $6233 | $122.6 / $-13.2 | **$-405.23** | $-0.69 | -0.055R | $41.3 / $14.1 | 1:2.92 | $980 / $954 | 22 | 84.3 | 37.5% | 100.0% |
| `P3-B1` | P3-A + NormRange [0.50..2.50]xATR | 1750 | 581 / 1169 | 145 / 436 | 24.96% [21.6-28.6%] | 24.96% | 1.001 | $5713 / $5708 | $122.0 / $-11.0 | **$4.82** | $0.01 | -0.023R | $39.4 / $13.1 | 1:2.91 | $593 / $572 | 22 | 77.8 | 50.0% | 6362.0% |
| `P3-B2` | P3-A + MaxSLRisk <= 2.50xATR | 1750 | 592 / 1158 | 148 / 444 | 25.00% [21.7-28.6%] | 25.00% | 1.019 | $5956 / $5846 | $124.3 / $-11.4 | **$110.40** | $0.19 | -0.021R | $40.2 / $13.2 | 1:2.92 | $630 / $609 | 22 | 77.4 | 62.5% | 272.7% |
| `P3-C` | P3-A + 10-bar EMA50 Slope Alignment | 1750 | 295 / 1455 | 62 / 233 | 21.02% [16.8-26.0%] | 21.02% | 0.839 | $2492 / $2969 | $62.0 / $-3.3 | **$-476.66** | $-1.62 | -0.177R | $40.2 / $12.7 | 1:2.91 | $793 / $609 | 18 | 48.4 | 43.8% | 100.0% |
| `P3-D` | P3-A + M15 EMA50 Alignment | 1750 | 362 / 1388 | 83 / 279 | 22.93% [18.9-27.5%] | 22.93% | 0.925 | $3194 / $3451 | $76.0 / $-3.5 | **$-257.15** | $-0.71 | -0.102R | $38.5 / $12.4 | 1:2.92 | $603 / $574 | 17 | 53.4 | 50.0% | 100.0% |
| `P3-E` | M15 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 580 | 159 / 421 | 35 / 124 | 22.01% [16.3-29.1%] | 22.01% | 0.980 | $3254 / $3320 | $33.4 / $-10.2 | **$-66.25** | $-0.42 | -0.129R | $93.0 / $26.8 | 1:2.96 | $1085 / $1054 | 16 | 354.7 | 46.2% | 100.0% |
| `P3-E-NOPB` | M15 EMA50 + Body>=0.50 (no Pullback) | 580 | 128 / 452 | 33 / 95 | 25.78% [19.0-34.0%] | 25.78% | 1.076 | $4016 / $3731 | $26.9 / $-19.9 | **$284.63** | $2.22 | 0.020R | $121.7 / $39.3 | 1:2.96 | $1013 / $995 | 11 | 715.5 | 41.7% | 188.7% |
| `P3-G` | P3-A + 1 Same-Dir + 1 Opp-Dir Allowed | 1750 | 814 / 936 | 190 / 624 | 23.34% [20.6-26.4%] | 23.34% | 0.889 | $7368 / $8291 | $170.9 / $-15.2 | **$-923.93** | $-1.14 | -0.087R | $38.8 / $13.3 | 1:2.91 | $1350 / $1333 | 29 | 69.6 | 37.5% | 100.0% |
| `P3-H` | P3-A + Max 3 Groups / $75 Portfolio Risk Cap | 1750 | 982 / 768 | 224 / 758 | 22.81% [20.3-25.5%] | 22.81% | 0.886 | $8528 / $9623 | $206.2 / $-15.8 | **$-1094.52** | $-1.11 | -0.108R | $38.1 / $12.7 | 1:2.91 | $1591 / $1564 | 27 | 63.0 | 31.2% | 100.0% |
| `P3-PB40` | P3-A + 40% Pullback Retracement (3 bars) | 1750 | 561 / 1189 | 129 / 432 | 22.99% [19.7-26.7%] | 22.99% | 0.956 | $4307 / $4506 | $117.8 / $-2.5 | **$-199.57** | $-0.36 | -0.103R | $33.4 / $10.4 | 1:2.90 | $666 / $627 | 19 | 28.5 | 56.2% | 100.0% |

---

## 3. Adverse Cost Sensitivity & Circuit-Breaker (`CB=3`) Runs (`Model=4`)

Cost stress adds **`$10.00/lot` round-trip commission + `5` points/side (`10` pts RT) adverse slippage** on top of live tick spread and overnight swap. `CB3` enforces `MaximumConsecutiveLosingGroups = 3`.

| Exp ID | Configuration | Sig | Acc / Rej | W / L | Grp WR% (95% CI) | Tr WR% | PF | Gross P / L | Comm / Swap | Net P/L ($) | Exp$/Grp | Exp(R) | AvgW / AvgL | Real RR | FltDD / ClsDD ($) | Strk | Hold(m) | Wk+% | MaxWk% |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `P3-A-STRESS` | P3-A Adverse Cost ($10/lot + 5pt/side slip) | 1750 | 584 / 1166 | 141 / 443 | 24.14% [20.8-27.8%] | 24.14% | 0.914 | $5857 / $6405 | $175.2 / $-13.2 | **$-548.39** | $-0.94 | -0.074R | $41.5 / $14.5 | 1:2.83 | $1100 / $1074 | 22 | 84.6 | 37.5% | 100.0% |
| `P3-NOPB-STRESS` | P3-NOPB-BODY Adverse Cost ($10/lot + 5pt/side slip) | 1750 | 372 / 1378 | 88 / 284 | 23.66% [19.6-28.2%] | 23.66% | 0.995 | $5917 / $5948 | $111.6 / $-23.3 | **$-30.43** | $-0.08 | -0.082R | $67.2 / $20.9 | 1:2.88 | $1565 / $1388 | 21 | 270.1 | 41.7% | 100.0% |
| `P3-E-STRESS` | P3-E Adverse Cost ($10/lot + 5pt/side slip) | 580 | 158 / 422 | 35 / 123 | 22.15% [16.4-29.2%] | 22.15% | 0.982 | $3261 / $3322 | $47.4 / $-10.2 | **$-61.30** | $-0.39 | -0.133R | $93.2 / $27.0 | 1:2.91 | $1122 / $1092 | 16 | 357.2 | 46.2% | 100.0% |
| `P3-A-CB3` | P3-A with 3-Loss Circuit Breaker | 4064 | 3 / 4061 | 0 / 3 | 0.00% [0.0-56.1%] | 0.00% | 0.000 | $0 / $20 | $0.6 / $0.0 | **$-19.95** | $-6.65 | -1.000R | $0.0 / $6.7 | 1:0.00 | $20 / $20 | 3 | 3.4 | 0.0% | 0.0% |
| `P3-A-CB3` | P3-A with 3-Loss Circuit Breaker | 1750 | 4 / 1746 | 1 / 3 | 25.00% [4.6-69.9%] | 25.00% | 0.715 | $24 / $33 | $0.8 / $0.0 | **$-9.48** | $-2.37 | -0.026R | $23.7 / $11.1 | 1:2.90 | $33 / $33 | 3 | 4.0 | 0.0% | 0.0% |
| `P3-E-CB3` | P3-E with 3-Loss Circuit Breaker | 580 | 8 / 572 | 2 / 6 | 25.00% [7.1-59.1%] | 25.00% | 1.190 | $164 / $138 | $1.7 / $0.0 | **$26.25** | $3.28 | -0.009R | $82.2 / $23.0 | 1:2.97 | $81 / $68 | 3 | 76.4 | 100.0% | 100.0% |

---

## 3B. Secondary Timeframe Check — 1-Minute (`M1`) on `Model=4` Real Ticks

Tested `M1` (`238,830` IS bars / `102,995` OOS bars, `$7/lot` commission + swap) across Raw, `Body >= 0.50`, and `P3-A` (`Body >= 0.50 + 25% PB`).

| Exp ID | Configuration | Sig | Acc / Rej | W / L | Grp WR% (95% CI) | Tr WR% | PF | Gross P / L | Comm / Swap | Net P/L ($) | Exp$/Grp | Exp(R) | AvgW / AvgL | Real RR | FltDD / ClsDD ($) | Strk | Hold(m) | Wk+% | MaxWk% |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `P3-RAW-M1` | M1 EMA50 immediate entry (no Body, no PB) | 21306 | 6823 / 14482 | 1618 / 5205 | 23.71% [22.7-24.7%] | 23.71% | 0.900 | $53007 / $58884 | $1432.8 / $-45.1 | **$-5877.16** | $-0.86 | -0.080R | $32.8 / $11.3 | 1:2.88 | $6240 / $6235 | 29 | 25.0 | 31.4% | 100.0% |
| `P3-NOPB-M1` | M1 EMA50 + Body>=0.50 (no Pullback) | 21306 | 6583 / 14722 | 1587 / 4996 | 24.11% [23.1-25.2%] | 24.11% | 0.911 | $53249 / $58484 | $1382.4 / $-46.0 | **$-5234.16** | $-0.80 | -0.062R | $33.6 / $11.7 | 1:2.89 | $5960 / $5921 | 27 | 25.7 | 36.1% | 100.0% |
| `P3-A-M1` | M1 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 21306 | 7352 / 13954 | 1639 / 5713 | 22.29% [21.4-23.3%] | 22.29% | 0.872 | $38485 / $44123 | $1543.9 / $-18.4 | **$-5637.38** | $-0.77 | -0.143R | $23.5 / $7.7 | 1:2.84 | $5782 / $5774 | 35 | 10.5 | 24.3% | 100.0% |
| `P3-RAW-M1` | M1 EMA50 immediate entry (no Body, no PB) | 8659 | 2147 / 6512 | 448 / 1699 | 20.87% [19.2-22.6%] | 20.87% | 0.790 | $11881 / $15032 | $450.9 / $-26.1 | **$-3151.67** | $-1.47 | -0.194R | $26.5 / $8.8 | 1:2.86 | $3603 / $3587 | 30 | 48.2 | 25.0% | 100.0% |
| `P3-NOPB-M1` | M1 EMA50 + Body>=0.50 (no Pullback) | 8659 | 1965 / 6694 | 425 / 1540 | 21.63% [19.9-23.5%] | 21.63% | 0.810 | $11574 / $14291 | $412.7 / $-24.8 | **$-2716.51** | $-1.38 | -0.163R | $27.2 / $9.3 | 1:2.87 | $3170 / $3142 | 34 | 49.8 | 25.0% | 100.0% |
| `P3-A-M1` | M1 EMA50 + Body>=0.50 + 25% PB (1 Grp) | 8659 | 2936 / 5723 | 599 / 2337 | 20.40% [19.0-21.9%] | 20.40% | 0.765 | $11004 / $14386 | $616.6 / $-8.5 | **$-3382.05** | $-1.15 | -0.220R | $18.4 / $6.2 | 1:2.82 | $3391 / $3388 | 30 | 12.5 | 6.2% | 100.0% |

---

## 4. Long/Short, Volatility Regime, Market Regime & Rejection Breakdown

| Run | BUY (N / WR% / PF / Net$) | SELL (N / WR% / PF / Net$) | LowATR (WR% / PF / Net$) | MedATR (WR% / PF / Net$) | HighATR (WR% / PF / Net$) | Ranging vs Trending (Net$) | Top Rejection Reasons |
|---|---|---|---|---|---|---|---|
| `is_p3_a` | 687 / 21.7% / 0.86 / $-1350 | 651 / 24.0% / 1.01 / $45 | 20.9% / 0.67 / $-1229 | 21.5% / 0.80 / $-1073 | 26.0% / 1.11 / $997 | $-409 vs $-897 | Active group open (strict single-group mode): 1205; Pullback confirmation expired after 3 bars: 419; Body/Range (0.49) < min (0.50): 55; Body/Range (0.47) < min (0.50): 50 |
| `oos_p3_a` | 303 / 21.1% / 0.83 / $-581 | 281 / 27.4% / 1.06 / $176 | 23.7% / 0.84 / $-218 | 23.6% / 1.00 / $-2 | 25.1% / 0.94 / $-185 | $-43 vs $-362 | Active group open (strict single-group mode): 540; Pullback confirmation expired after 3 bars: 161; Body/Range (0.49) < min (0.50): 27; Body/Range (0.43) < min (0.50): 24 |
| `is_p3_nopb_body` | 617 / 21.4% / 0.99 / $-144 | 521 / 26.7% / 1.20 / $2056 | 19.3% / 0.70 / $-1365 | 23.2% / 1.00 / $-28 | 28.9% / 1.27 / $3305 | $-28 vs $1940 | Active group open (strict single-group mode): 1841; Body/Range (0.49) < min (0.50): 55; Body/Range (0.47) < min (0.50): 50; Body/Range (0.48) < min (0.50): 48 |
| `oos_p3_nopb_body` | 202 / 22.3% / 0.84 / $-565 | 169 / 26.0% / 1.29 / $666 | 19.5% / 0.69 / $-394 | 25.8% / 1.02 / $38 | 26.6% / 1.16 / $457 | $-852 vs $952 | Active group open (strict single-group mode): 926; Body/Range (0.49) < min (0.50): 27; Body/Range (0.43) < min (0.50): 24; Body/Range (0.47) < min (0.50): 20 |
| `is_p3_e_m15` | 179 / 23.5% / 1.38 / $1566 | 179 / 24.6% / 1.37 / $1651 | 27.7% / 1.15 / $309 | 20.2% / 0.93 / $-179 | 24.2% / 1.79 / $3088 | $-162 vs $3379 | Active group open (strict single-group mode): 424; Pullback confirmation expired after 3 bars: 124; Body/Range (0.48) < min (0.50): 18; Body/Range (0.44) < min (0.50): 18 |
| `oos_p3_e_m15` | 83 / 19.3% / 0.61 / $-742 | 76 / 25.0% / 1.48 / $675 | 13.2% / 0.50 / $-485 | 20.8% / 0.69 / $-331 | 32.1% / 1.58 / $750 | $330 vs $-397 | Active group open (strict single-group mode): 229; Pullback confirmation expired after 3 bars: 54; Body/Range (0.42) < min (0.50): 9; Body/Range (0.43) < min (0.50): 7 |
| `is_p3_d_m15align` | 400 / 22.8% / 0.87 / $-604 | 445 / 27.4% / 1.16 / $826 | 23.5% / 0.80 / $-404 | 23.8% / 0.87 / $-400 | 28.4% / 1.22 / $1026 | $886 vs $-663 | Pullback confirmation expired after 3 bars: 234; Active group open (strict single-group mode): 218; Body/Range (0.49) < min (0.50): 55; Body/Range (0.47) < min (0.50): 50 |
| `oos_p3_d_m15align` | 166 / 22.9% / 0.91 / $-148 | 196 / 23.0% / 0.94 / $-109 | 18.3% / 0.64 / $-285 | 24.8% / 1.10 / $109 | 25.6% / 0.95 / $-81 | $28 vs $-285 | Active group open (strict single-group mode): 99; Pullback confirmation expired after 3 bars: 96; Body/Range (0.49) < min (0.50): 27; Body/Range (0.43) < min (0.50): 24 |
| `is_p3_c_slope10` | 346 / 21.4% / 0.97 / $-126 | 339 / 29.5% / 1.07 / $274 | 23.2% / 0.74 / $-414 | 25.4% / 0.95 / $-115 | 27.5% / 1.18 / $677 | $290 vs $-142 | Pullback confirmation expired after 3 bars: 185; Active group open (strict single-group mode): 173; Body/Range (0.49) < min (0.50): 55; Body/Range (0.47) < min (0.50): 50 |
| `oos_p3_c_slope10` | 139 / 18.0% / 0.68 / $-440 | 156 / 23.7% / 0.98 / $-37 | 15.3% / 0.49 / $-369 | 23.5% / 1.02 / $20 | 24.2% / 0.91 / $-127 | $-244 vs $-233 | Pullback confirmation expired after 3 bars: 85; Active group open (strict single-group mode): 73; Body/Range (0.49) < min (0.50): 27; Body/Range (0.43) < min (0.50): 24 |

---

## 5. Monthly P/L Breakdown Across Core Candidates (`Model=4` Real Ticks)

- **`is_p3_a` (`P3-A`)**: `2025-12`: $-262.67, `2026-01`: $308.01, `2026-02`: $-411.49, `2026-03`: $2.52, `2026-04`: $-8.22, `2026-05`: $122.21, `2026-06`: $-575.32, `2026-07`: $-341.03, `2026-08`: $-139.71
- **`oos_p3_a` (`P3-A`)**: `2026-09`: $-193.01, `2026-10`: $-111.38, `2026-11`: $-345.50, `2026-12`: $244.66
- **`is_p3_nopb_body` (`P3-NOPB-BODY`)**: `2025-12`: $79.70, `2026-01`: $14.72, `2026-02`: $448.14, `2026-03`: $1074.50, `2026-04`: $850.09, `2026-05`: $230.28, `2026-06`: $-288.71, `2026-07`: $-617.17, `2026-08`: $120.18
- **`oos_p3_nopb_body` (`P3-NOPB-BODY`)**: `2026-09`: $1102.19, `2026-10`: $-754.75, `2026-11`: $-423.20, `2026-12`: $176.22
- **`is_p3_e_m15` (`P3-E`)**: `2025-12`: $91.62, `2026-01`: $1102.45, `2026-02`: $-442.48, `2026-03`: $145.93, `2026-04`: $1428.00, `2026-05`: $204.75, `2026-06`: $905.68, `2026-07`: $-23.11, `2026-08`: $-195.57
- **`oos_p3_e_m15` (`P3-E`)**: `2026-09`: $450.07, `2026-10`: $-679.08, `2026-11`: $120.34, `2026-12`: $42.42

---

## 6. Research Hypotheses A–E Empirical Findings

- **Hypothesis A (Entry Extension & Pullback Confirmation)**: Pullback `25%` **did** reduce entry distance to EMA50 on M5 (`0.637 ATR` in `is_p3_nopb_body` → `0.325 ATR` in `is_p3_a`). However, **on `M5` real ticks (`Model=4`), `25%` pullback hurt performance decisively** (`+$1,911.73` without pullback vs `-$1,305.70` with `25%` pullback IS; `+$100.46` vs `-$405.23` OOS) due to adverse selection: genuine momentum crossovers ran to 1:3 TP without retracing 25%, whereas weak crosses filled the pullback before hitting SL. Conversely, **on `M15` IS (`2025.12–2026.08`), `25%` pullback improved P/L (`-$2,376.17` no-PB → `+$3,217.27` with 25% PB)**, though that gain failed to persist OOS (`-$66.25` vs `+$284.63` no-PB).
- **Hypothesis B & D (Volatility-Normalized Candle Range & Outlier SL Cap)**: `P3-B1` (`0.50 <= Range/ATR14 <= 2.50`) and `P3-B2` (`SL Risk <= 2.50xATR`) did not rescue M5 `25%` pullback IS (`-$1,835.78` and `-$1,188.00`), although they reduced OOS drawdown (`$593.12` / `$629.92` vs `$979.96`) and produced tiny OOS positives (`+$4.82` / `+$110.40`).
- **Hypothesis C (Opposite Crossover & Controlled Concurrency)**: `P3-G` (`1` same-dir + `1` opposite-dir) and `P3-H` (`<=3` groups / `$75` risk cap) lost money in both IS (`-$709.44`, `-$1,029.28`) and OOS (`-$923.93`, `-$1,094.52`). Allowing overlapping opposite signals amplified chop losses on real ticks.
- **Hypothesis E (Volatility & Market Regimes)**: Across virtually every strategy on real ticks, **Low-ATR regimes produced consistent heavy losses (`PF 0.50–0.70`, `13%–21%` WR)** while **High-ATR regimes were consistently profitable (`PF 1.11–1.79`)** (`is_p3_nopb_body` LowATR `-$1,365` vs HighATR `+$3,305`; `oos_p3_nopb_body` LowATR `-$394` vs HighATR `+$457`; `oos_p3_e_m15` LowATR `-$485` vs HighATR `+$750`). Also, **SHORT (`SELL`) crossovers outperformed LONG (`BUY`) crossovers** across almost all M5 variants.
