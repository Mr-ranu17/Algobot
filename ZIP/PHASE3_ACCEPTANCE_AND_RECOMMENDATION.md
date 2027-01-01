# Phase 3 — Out-of-Sample Validation, Acceptance Matrix & Final Recommendation

**Assessment Basis**: All runs executed strictly on **`Model=4` ('Every tick based on real ticks')** over the maximum verified `MetaQuotes-Demo` XAUUSD real-tick window (`2025.12.18–2026.12.18`), split chronologically 70% In-Sample (`2025.12.18–2026.08.31`) / 30% Out-of-Sample (`2026.09.01–2026.12.18`) with `$7/lot` RT commission and overnight swap.

---

## 1. Out-of-Sample Retention & Combined 12-Month Performance

| Candidate | IS Groups / WR% / PF / Net$ | OOS Groups / WR% / PF / Net$ | OOS WR Retention | OOS PF Retention | Combined 12-Mo Net$ | Combined MaxDD$ |
|---|---|---|---|---|---:|---:|
| `P3-RAW` | 1321 / 24.15% / 1.035 / $918.02 | 417 / 22.54% / 1.013 / $78.58 | 93.3% | 97.8% | **$996.60** | $1835.27 |
| `P3-NOPB-BODY` | 1138 / 23.81% / 1.082 / $1911.73 | 371 / 23.99% / 1.017 / $100.46 | 100.7% | 94.0% | **$2012.19** | $1457.12 |
| `P3-A` | 1338 / 22.80% / 0.929 / $-1305.70 | 584 / 24.14% / 0.935 / $-405.23 | 105.9% | 100.6% | **$-1710.93** | $1935.73 |
| `P3-B1` | 1342 / 22.73% / 0.893 / $-1835.78 | 581 / 24.96% / 1.001 / $4.82 | 109.8% | 112.0% | **$-1830.96** | $2095.25 |
| `P3-B2` | 1358 / 23.12% / 0.932 / $-1188.00 | 592 / 25.00% / 1.019 / $110.40 | 108.1% | 109.4% | **$-1077.60** | $1970.56 |
| `P3-C` | 685 / 25.40% / 1.019 / $148.09 | 295 / 21.02% / 0.839 / $-476.66 | 82.7% | 82.4% | **$-328.57** | $826.21 |
| `P3-D` | 845 / 25.21% / 1.023 / $222.69 | 362 / 22.93% / 0.925 / $-257.15 | 91.0% | 90.5% | **$-34.46** | $1228.89 |
| `P3-E` | 358 / 24.02% / 1.377 / $3217.27 | 159 / 22.01% / 0.980 / $-66.25 | 91.6% | 71.2% | **$3151.02** | $1156.01 |
| `P3-E-NOPB` | 265 / 20.75% / 0.786 / $-2376.17 | 128 / 25.78% / 1.076 / $284.63 | 124.2% | 136.9% | **$-2091.54** | $3669.38 |
| `P3-G` | 1852 / 24.14% / 0.970 / $-709.44 | 814 / 23.34% / 0.889 / $-923.93 | 96.7% | 91.6% | **$-1633.37** | $1349.62 |
| `P3-H` | 2124 / 24.01% / 0.958 / $-1029.28 | 982 / 22.81% / 0.886 / $-1094.52 | 95.0% | 92.5% | **$-2123.80** | $1621.60 |
| `P3-PB40` | 1278 / 23.32% / 0.881 / $-1569.82 | 561 / 22.99% / 0.956 / $-199.57 | 98.6% | 108.5% | **$-1769.39** | $1955.42 |

---

## 2. Formal Phase 3 Acceptance Matrix (Locked Gates)

**Locked Gates**: `Group WR >= 40%` (IS & OOS) | `R:R = 1:3` | `PF >= 1.35` (IS & OOS) | `Net Exp > $0` | `OOS Groups >= 300` | `Weekly Profitability >= 70%` | `Max Week Profit Conc <= 25%` | `Net Profitable under Cost Stress`.

| Candidate | WR>=40% (IS/OOS) | PF>=1.35 (IS/OOS) | Net>0 (IS/OOS) | OOS N>=300 | Wk+>=70% (IS/OOS) | Conc<=25% (IS/OOS) | Stress Net>0 | Failed Gates Count | Final Decision |
|---|---|---|---|---|---|---|---|---:|---|
| `P3-RAW` | FAIL (24.1%/22.5%) | FAIL (1.04/1.01) | PASS | PASS | FAIL (50%/42%) | FAIL (78%/739%) | FAIL ($-30.43) | 4 | **FAIL — RETURN TO RESEARCH** |
| `P3-NOPB-BODY` | FAIL (23.8%/24.0%) | FAIL (1.08/1.02) | PASS | PASS | FAIL (56%/42%) | FAIL (42%/586%) | FAIL ($-30.43) | 4 | **FAIL — RETURN TO RESEARCH** |
| `P3-A` | FAIL (22.8%/24.1%) | FAIL (0.93/0.93) | FAIL ($-1306/$-405) | PASS | FAIL (41%/38%) | FAIL (100%/100%) | FAIL ($-548.39) | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-B1` | FAIL (22.7%/25.0%) | FAIL (0.89/1.00) | FAIL ($-1836/$5) | PASS | FAIL (41%/50%) | FAIL (100%/6362%) | Not Run | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-B2` | FAIL (23.1%/25.0%) | FAIL (0.93/1.02) | FAIL ($-1188/$110) | PASS | FAIL (41%/62%) | FAIL (100%/273%) | Not Run | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-C` | FAIL (25.4%/21.0%) | FAIL (1.02/0.84) | FAIL ($148/$-477) | FAIL (295) | FAIL (49%/44%) | FAIL (203%/100%) | N/A (failed OOS) | 6 | **FAIL — RETURN TO RESEARCH** |
| `P3-D` | FAIL (25.2%/22.9%) | FAIL (1.02/0.93) | FAIL ($223/$-257) | PASS | FAIL (54%/50%) | FAIL (197%/100%) | N/A (failed OOS) | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-E` | FAIL (24.0%/22.0%) | FAIL (1.38/0.98) | FAIL ($3217/$-66) | FAIL (159) | FAIL (57%/46%) | FAIL (48%/100%) | FAIL ($-61.30) | 6 | **FAIL — RETURN TO RESEARCH** |
| `P3-E-NOPB` | FAIL (20.8%/25.8%) | FAIL (0.79/1.08) | FAIL ($-2376/$285) | FAIL (128) | FAIL (35%/42%) | FAIL (100%/189%) | Not Run | 6 | **FAIL — RETURN TO RESEARCH** |
| `P3-G` | FAIL (24.1%/23.3%) | FAIL (0.97/0.89) | FAIL ($-709/$-924) | PASS | FAIL (43%/38%) | FAIL (100%/100%) | N/A (failed OOS) | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-H` | FAIL (24.0%/22.8%) | FAIL (0.96/0.89) | FAIL ($-1029/$-1095) | PASS | FAIL (46%/31%) | FAIL (100%/100%) | N/A (failed OOS) | 5 | **FAIL — RETURN TO RESEARCH** |
| `P3-PB40` | FAIL (23.3%/23.0%) | FAIL (0.88/0.96) | FAIL ($-1570/$-200) | PASS | FAIL (35%/56%) | FAIL (100%/100%) | N/A (failed OOS) | 5 | **FAIL — RETURN TO RESEARCH** |

---

## 3. Win-Rate & Expectancy Mathematical Diagnosis

1. **Why `>= 40%` Win Rate at `1:3` R:R Failed Across All Candidates**: At a `1:3` reward-to-risk ratio, a `40%` win rate corresponds to an expected return of $+0.60\,R$ per group before costs (`Profit Factor = (0.40 * 3) / 0.60 = 2.00`). Across all 32 `Model=4` real-tick tests (`147.9M` ticks), observed EMA 50 crossover group win rates clustered tightly between **`20.75%` and `25.78%`**, with every single 95% Wilson confidence upper bound sitting below **`29.5%`** (e.g., `P3-A OOS: [20.85%, 27.78%]`, `P3-NOPB-BODY OOS: [19.92%, 28.59%]`, `P3-E OOS: [16.27%, 29.07%]`).
2. **Why `Model=1` Misled Phase 2**: Phase 2 1-minute OHLC screening showed `31.6%–33.9%` WR on `P3-A` because synthetic M1 interpolation artificially filled `25%` pullbacks at favorable prices. On true **`Model=4` real ticks**, M5 `25%` pullback dropped to `22.80%` WR (`-$1,305.70` IS) and `24.14%` WR (`-$405.23` OOS).
3. **Why Dollar Net P/L Can Disagree with R-Expectancy**: `is_p3_e_m15` achieved `PF 1.377` (`+$3,217.27`) despite a `24.02%` win rate and negative per-trade `R`-expectancy (`-0.049 R`) only because **larger-range volatile candles happened to hit 1:3 winners**, concentrating **`47.9%`** of all profit into a single week (`2026-W15`). As soon as volatility normalized in OOS, `P3-E` reverted to `22.01%` WR, `PF 0.980`, `-$66.25`.

---

## 4. Drawdown, Portfolio Risk & Circuit-Breaker Analysis

- **Strict Single-Group vs Portfolio Overlap**: Single-group mode (`P3-A`, `0.03` lots max) incurred `$1,935.73` IS / `$979.96` OOS floating drawdown. Allowing `1 same + 1 opposite` (`P3-G`) increased IS trades by `38%` (`1,852`) and OOS trades by `39%` (`814`) while worsening OOS drawdown (`$1,349.62`) and doubling OOS losses (`-$923.93`). Capping at `3` groups / `$75` risk (`P3-H`) yielded `-$1,029.28` IS and `-$1,094.52` OOS (`$1,591.14` OOS DD).
- **Production 3-Loss Circuit Breaker (`MaximumConsecutiveLosingGroups = 3`)**: At `22%–25%` group win rate, the probability of a 3-loss streak occurring within any sequence is near-certain (`max_consec_losses` reached **`13` to `24`** in unconstrained runs). Consequently, `CB3` halted trading almost immediately in all runs (`is_p3_a_cb3` stopped after `3` groups at `-$19.95`; `oos_p3_a_cb3` after `4` groups at `-$9.48`; `oos_p3_e_cb3` after `8` groups at `+$26.25`).

---

## 5. Final Recommendation & Unresolved Risks

### Decision: **NO CANDIDATE PROMOTED TO LIVE EXECUTION**
Every Phase 3 candidate is formally classified **`FAIL — RETURN TO RESEARCH`** against the locked Phase 3 acceptance criteria (`>= 40%` WR, `PF >= 1.35`, `>= 70%` weekly profitability, `<= 25%` concentration, positive under cost stress). Notice also that `M15` candidates had `< 300` OOS groups (`128`–`159`), representing an additional sample-size limitation.

### Strongest Relative Performer Observed
- **`P3-NOPB-BODY` (`M5 EMA50 + Body/Range >= 0.50`, immediate entry without pullback, 1 active group)** was the **only** configuration net profitable across both In-Sample (`+$1,911.73`, `PF 1.082`) and Out-of-Sample (`+$100.46`, `PF 1.017`, `23.99%` WR, `$2,012.19` 12-month combined net P/L), though it turned slightly negative under harsh stress costs (`-$30.43` OOS at `$10/lot` + `10` pts RT slippage) and remains well below institutional deployment thresholds.

### Recommended Next Research Directions (If Iterating Phase 3)
1. **Volatility-Regime Gating**: Test excluding `LowATR` bottom-tercile market periods (`PF 0.50–0.70` consistently across every strategy) using percentile/rolling-quantile ATR ranking rather than laggy SMA ratios.
2. **Re-align Target Win-Rate vs R:R**: Either relax the `40%` win-rate gate to reflect `1:3` trend-following reality (`>= 28%` WR at `PF >= 1.35`), **or** evaluate `1:1.5` / `1:2.0` asymmetric exit structures where `40%+` win rate is structurally achievable without BE choking runners.
3. **Structural Entry Redesign Beyond Raw Crossover**: Replace simple EMA50 crossover + short pullback with pullbacks to EMA50 *after an established trend swing*, or test longer lookback regime confirmation.

### Unresolved Risks & Limitations
- **Real-Tick Window Length**: `MetaQuotes-Demo` serves real ticks starting `2025.12.18` (`12.0` months total; `3.6` months OOS). Multi-year real-tick data from a dedicated broker/tick provider is needed to obtain `>= 300` OOS groups on `M15`.
- **Broker Cost Sensitivity**: Edge is currently thin (`PF 1.017` OOS on `P3-NOPB-BODY`); modest `5`-point slippage per side erased OOS profits (`+$100.46` → `-$30.43`).
- **Safe Execution**: Zero live orders were ever placed; Phase 3 EA enforces paper-only simulation.
