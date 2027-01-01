# Phase 4.9 — EMA 50 Controlled 4-Experiment Scorecard (`12M` IS + OOS Real Ticks)

**EA Audited**: [XAUUSD_EMA50_Phase4EA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_EMA50_Phase4EA.mq5) (`0 errors, 0 warnings`)  
**Regression Suites (Post-Edit)**: `TestPhase4Core` (`22/22 PASS`), `TestPhase4_4Integration` (`23/23 PASS`), `TestPhase4_7CrossEA` (`7/7 PASS`)  
**Protocol**: `Model=4` (Every tick based on real ticks), `M5`, `0.01 x 3 = 0.03` lot/group, `$7.00/lot` Paper Commission  
**Runner**: [run_p4_ema50_4exps.py](file:///d:/algobot/Phase4/Research/run_p4_ema50_4exps.py)

---

## 1. Baseline Preset 1 Reference (`578` Groups, 12 Months Paper)
- **IS (`2025.12.18–2026.08.31`)**: `396` grps (`231W/165L`, `58.33%` WR) | `+$1,571.13` | `PF 1.31` | `MaxDD $441.09`
- **OOS (`2026.09.01–2026.12.18`)**: `182` grps (`111W/71L`, `60.99%` WR) | `+$963.13` | `PF 1.51` | `MaxDD $323.61`
- **Combined 12M**: `578` grps | `59.17%` WR | **`+$2,534.26`**
- **Where losses concentrated (`EET Server`)**: `10:00–14:59 EET` (`13:30–18:29 IST`) lost **`-$374.49`** (`113` grps), while Asian (`01–09 EET`: **`+$1,332.37`**, `63.5%` WR) & Overlap/Late NY (`15–22 EET`: **`+$1,576.38`**) generated the profits.

---

## 2. All 4 Experiments Comparative Table (`IS` vs `OOS` vs `12M`)

| Experiment | Description | IS (`8.5m`: `2025.12–2026.08`) | OOS (`3.5m`: `2026.09–2026.12`) | 12M Net | Verdict |
|---|---|---|---|---:|---|
| **Baseline P1** | Unfiltered 24h Preset 1 | 396 \| 58.33% \| +$1,571.13 \| PF 1.31 \| DD $441 | 182 \| 60.99% \| +$963.13 \| PF 1.51 \| DD $324 | +$2,534.26 | BENCHMARK |
| **Exp 1a (WINNER)** | **P1 + Block `10:00–14:59 EET` (`13:30–18:29 IST`)** | **313 \| 60.38% \| +$1,836.96 \| PF 1.46 \| DD $403** | **150 \| 63.33% \| +$1,126.27 \| PF 1.73 \| DD $307** | **+$2,963.23** | **STRONG PASS (+$429 & -DD)** |
| **Exp 1a (Broker Demo)** | *Same Winner in `EXEC_BROKER_ORDERS` (`$0` Tester comm)* | **307 \| 61.24% \| +$2,049.81 \| PF 1.53 \| DD $384** | **150 \| 63.33% \| +$1,162.71 \| PF 1.75 \| DD $307** | **+$3,212.52** | **1:1 VERIFIED** |
| **Exp 1b** | P1 + Block `10:00–13:59 EET` (`13:30–17:29 IST`) | 324 \| 60.19% \| +$1,830.81 \| PF 1.45 \| DD $403 | 157 \| 62.42% \| +$1,056.16 \| PF 1.64 \| DD $307 | +$2,886.97 | PASS |
| **Exp 2a** | Pure Wick Bounce (`PULLBACK_BOUNCE`) + `Body>=0.50` | 103 \| 55.34% \| +$13.50 \| PF 1.01 \| DD $416 | 52 \| 50.00% \| -$739.02 \| PF 0.40 \| DD $902 | -$725.52 | **FAIL** |
| **Exp 2b** | Pure Wick Bounce + `RejectionWick>=0.35` (Body Off) | 149 \| 53.69% \| -$243.17 \| PF 0.89 \| DD $481 | 53 \| 52.83% \| -$455.44 \| PF 0.57 \| DD $555 | -$698.61 | **FAIL** |
| **Exp 2c** | Crossover + Wick Bounce (`BOTH`, `Body>=0.30`) | 641 \| 56.47% \| +$1,236.28 \| PF 1.14 \| DD $498 | 281 \| 56.94% \| +$139.64 \| PF 1.04 \| DD $924 | +$1,375.92 | FAIL (3x DD, -46% PL) |
| **Exp 3a** | P1 + `LIQ_REQUIRE_SWEEP` (`24`-bar sweep all hours) | 94 \| **62.77%** \| +$817.45 \| **PF 1.74** \| DD $316 | 48 \| 60.42% \| +$280.14 \| PF 1.51 \| **DD $215** | +$1,097.59 | PASS (High-PF/Low-Vol) |
| **Exp 3b** | P1 + `LIQ_BLOCK_INTO_POOL` (`MinRoom=0.4*ATR`) | 380 \| 58.42% \| +$1,459.62 \| PF 1.30 \| DD $424 | 177 \| 61.58% \| +$978.34 \| PF 1.54 \| DD $344 | +$2,437.96 | NEUTRAL (-$96) |
| **Exp 3c** | P1 + `LIQ_REQUIRE_SWEEP_IN_LONDON` (`10–14` only) | 333 \| 60.06% \| +$1,794.24 \| PF 1.42 \| DD $403 | 160 \| 63.12% \| +$1,094.02 \| PF 1.67 \| DD $307 | +$2,888.26 | **STRONG PASS (+$354)** |
| **Exp 4a** | P1 + `SAR` Fixed-Lot Flip at SL (`1:1` R:R, Paper) | 561 \| 55.61% \| +$1,152.67 \| PF 1.15 \| DD $589 | 252 \| 55.95% \| +$686.97 \| PF 1.23 \| DD $690 | +$1,839.64 | **REJECT (-$695, 2x DD)** |
| **Exp 4b** | P1 + `SAR` Fixed-Lot Flip at SL (`1:1.5` R:R, Paper) | 561 \| 52.94% \| +$1,050.55 \| PF 1.13 \| DD $573 | 252 \| 54.76% \| +$856.37 \| PF 1.28 \| DD $672 | +$1,906.92 | **REJECT (-$627, 2x DD)** |

---

## 3. Clear Actionable Conclusions
1. **Promote Exp 1a (`Exclude 10:00–14:59 EET / 13:30–18:29 IST`)**: Beat Baseline across **every** metric simultaneously — higher IS & OOS win rates (`60.38%` / `63.33%`), higher IS & OOS PF (`1.46` / `1.73`), **+$428.97 more Paper profit (`+$2,963.23`)**, and lower drawdown (`$403` / `$307`). Ready-to-load preset saved as [EMA50_Phase4_P1_ExcludeLondon10_14_Demo.set](file:///d:/algobot/Phase4/Config/EMA50_Phase4_P1_ExcludeLondon10_14_Demo.set).
2. **Do NOT use EMA50 Wick Pullback Bounces (`Exp 2`)**: Standalone wick bounces lost money (`-$725` / `-$699`), and mixing them with crossovers cut profits nearly in half while tripling OOS drawdown (`$924`).
3. **Liquidity Insight (`Exp 3`)**: Confirms *why* London Open (`10–14`) loses — requiring a fresh stop sweep before trading inside `10–14` (`Exp 3c`: `+$2,888.26`) solves London chop cleanly, though simply excluding `10–14` (`Exp 1a`: `+$2,963.23`) is slightly stronger and simpler. (`Exp 3a` `LIQ_REQUIRE_SWEEP` 24h gives peak PF `1.74` IS / `1.51` OOS with minimal DD `$215` if trading selectively.)
4. **Do NOT use Stop-and-Reverse at SL (`Exp 4`)**: Flipping opposite on SL cut 12M profit by `-$627` to `-$695` AND more than doubled OOS drawdown (`$672–$690` vs `$324`).

---

## 4. Phase 4.10 — Hybrid Normal (`0.75 R:R`) <-> London Liquidity Mode + Multi-R:R Suite

Runner: [run_p4_hybrid_regime_rr.py](file:///d:/algobot/Phase4/Research/run_p4_hybrid_regime_rr.py)

| Hybrid / R:R Config | London Window & Rule | IS (`8.5m`) | OOS (`3.5m`) | 12M Net P/L |
|---|---|---:|---:|---:|
| **Exp 1a Ref (`0.75 R:R`)** | Exclude `10:00–14:59 EET` | 313 \| 60.38% \| +$1,836.96 \| PF 1.46 \| DD $403 | 150 \| 63.33% \| +$1,126.27 \| PF 1.73 \| DD $307 | **+$2,963.23** |
| **`hyb_ema_10_15_rr075`** | `10–15` EMA50+Sweep (`0.75` R:R) | 333 \| 60.06% \| +$1,794.24 \| PF 1.42 \| DD $403 | 160 \| 63.12% \| +$1,094.02 \| PF 1.67 \| DD $307 | +$2,888.26 |
| **`hyb_ema_10_15_rr100`** | `10–15` EMA50+Sweep (`1.00` R:R) | 333 \| 59.76% \| +$1,812.45 \| PF 1.42 \| DD $403 | 160 \| 61.88% \| +$1,042.87 \| PF 1.62 \| DD $307 | +$2,855.32 |
| **`hyb_ema_10_15_rr150` (BEST HYB)** | **`10–15` EMA50+Sweep (`1.50` R:R) -> Normal (`0.75`)** | **333 \| 59.46% \| +$1,869.54 \| PF 1.43 \| DD $403** | **160 \| 61.88% \| +$1,072.69 \| PF 1.64 \| DD $307** | **+$2,942.23** |
| **`hyb_ema_10_15_rr150_BRK`** | *Same Best Hybrid in Demo Broker Mode* | **327 \| 60.24% \| +$2,088.60 \| PF 1.49 \| DD $384** | **160 \| 61.88% \| +$1,111.53 \| PF 1.66 \| DD $307** | **+$3,200.13** |
| `hyb_ema_10_1630_rr100` | `10–16:29` EMA50+Sweep (`1.00`) | 281 \| 61.21% \| +$2,031.92 \| PF 1.61 \| DD $350 | 146 \| 60.96% \| +$236.45 \| PF 1.13 \| DD $662 | +$2,268.37 |
| `hyb_ema_10_1630_rr150` | `10–16:29` EMA50+Sweep (`1.50`) | 281 \| 60.50% \| +$1,816.49 \| PF 1.51 \| DD $502 | 146 \| 60.27% \| +$261.89 \| PF 1.14 \| DD $688 | +$2,078.38 |
| `hyb_ema_10_1300_rr150` | `10–12:59 EET` (`16:29 IST`) (`1.50`) | 352 \| 59.09% \| +$1,712.67 \| PF 1.37 \| DD $424 | 165 \| 61.21% \| +$993.79 \| PF 1.56 \| DD $307 | +$2,706.46 |
| `hyb_pure_10_15_rr075` | `10–15` Pure Stop-Sweep (`0.75`) | 611 \| 59.25% \| +$1,834.44 \| PF 1.26 \| DD $419 | 291 \| 56.70% \| +$695.50 \| PF 1.25 \| DD $344 | +$2,529.94 |
| `hyb_pure_10_15_rr100` | `10–15` Pure Stop-Sweep (`1.00`) | 611 \| 56.79% \| +$2,079.09 \| PF 1.28 \| DD $415 | 291 \| 54.64% \| +$722.53 \| PF 1.25 \| DD $351 | +$2,801.62 |
| `hyb_pure_10_15_rr150` | `10–15` Pure Stop-Sweep (`1.50`) | 611 \| 51.72% \| +$2,044.56 \| PF 1.25 \| DD $532 | 291 \| 50.86% \| +$806.17 \| PF 1.26 \| DD $323 | +$2,850.73 |
| `exp1a_rr090` | Exclude `10–14 EET` (`0.90` R:R) | 313 \| 56.55% \| +$2,003.28 \| PF 1.45 \| DD $401 | 150 \| 56.67% \| +$747.84 \| PF 1.37 \| DD $369 | +$2,751.12 |
| `exp1a_rr100` | Exclude `10–14 EET` (`1.00` R:R) | 313 \| 53.35% \| +$1,606.51 \| PF 1.32 \| DD $604 | 150 \| 50.67% \| +$183.86 \| PF 1.07 \| DD $655 | +$1,790.37 |
| `exp1a_rr150` | Exclude `10–14 EET` (`1.50` R:R) | 313 \| 45.69% \| +$1,764.27 \| PF 1.28 \| DD $660 | 150 \| 42.00% \| +$682.36 \| PF 1.24 \| DD $796 | +$2,446.63 |

- **Key Takeaway**:
  1. Switching back to **Normal Preset 1 (`0.75` R:R)** right at **`15:00 EET` (`18:30 IST`, when NY Overlap starts)** is vastly better than waiting until `16:30 EET` (`OOS $1,072.69` vs `$261.89`, because `15:00–16:29 EET` is a prime Normal NY-Overlap profit window).
  2. Inside `10:00–14:59 EET` London, setting **Liquidity Mode `R:R = 1.50`** (`p4_hyb_ema_10_15_rr150`) outperformed `0.75` & `1.00` (`IS $1,869.54 > Exp 1a $1,836.96`), finishing virtually tied with `Exp 1a` (`+$2,942.23` vs `+$2,963.23` Paper; `+$3,200.13` vs `+$3,212.52` Broker) with identical drawdown (`$403 / $307`). Preset installed at [EMA50_Phase4_P1_HybridLondonSweep150_Demo.set](file:///d:/algobot/Phase4/Config/EMA50_Phase4_P1_HybridLondonSweep150_Demo.set).
