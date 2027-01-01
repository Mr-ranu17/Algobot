# VWAP + 9 EMA Strategy — Research Specification & Evaluation Report (`Phase 4`)

**EA Entrypoint**: `d:\algobot\Phase4\Experts\XAUUSD_VWAP9EMA_EA.mq5`  
**Strategy Modules**: `VWAPCalculator.mqh`, `VWAP9EMASignal.mqh`  
**MagicNumber Namespace**: `430000` (`P4_MAGIC_VWAP9EMA_DEFAULT`)  
**Status**: **RESEARCH BASELINE / NEGATIVE EXPECTANCY — DO NOT DEPLOY ON REAL ACCOUNT**

---

## 1. Internal Tick-Volume VWAP Definition (`VWAPCalculator.mqh`)
No synthetic substitute method is used. For every completed candle (`Bar >= 1`):
$$\text{TypicalPrice}_i = \frac{\text{High}_i + \text{Low}_i + \text{Close}_i}{3}, \qquad \text{VWAP}_t = \frac{\sum_{i \in \text{session}(t)} (\text{TypicalPrice}_i \times \text{TickVolume}_i)}{\sum_{i \in \text{session}(t)} \text{TickVolume}_i}$$

- **Session Boundary**: Configurable broker server hour (`VWAPResetHour`, default `0` = server midnight), shifting timestamp `-VWAPResetHour * 3600` to form exact session boundaries without midnight drift.
- **Data Integrity Guards**: Zero/missing `tick_volume` bars are skipped cleanly without dividing by zero; requires `VWAPMinWarmupBars` (default `3` valid-volume bars) after each session reset before signals activate.

---

## 2. Completed-Candle Crossover Logic (`VWAP9EMASignal.mqh`)
Evaluated once per newly completed M5 candle (zero Bar `0` use):
- **BUY**: `EMA9[2] <= VWAP[2] && EMA9[1] > VWAP[1]`
- **SELL**: `EMA9[2] >= VWAP[2] && EMA9[1] < VWAP[1]`
- Baseline entry/risk defaults: `ATR(14) * 1.50` SL, `1:2.0` R:R TP, `MaxOpenGroups = 1`, `AllowSimultaneousOpposite = false`, `0.01` lot, `MaxAllowedSpreadPoints = 35.0`. Optional confirmation filters (`EnableCandleBodyFilter = false`) remain disabled in baseline and are tested independently.

---

## 3. Historical Performance (`Model=4` Real Ticks, XAUUSD M5)

| Run ID | Split / Window | Config / Mode | Signals | Accepted | Win Rate | Net P/L | PF | Expectancy | MaxDD |
|---|---|---|---|---|---|---|---|---|---|
| `p4_7_vwap_is_paper` | IS (`2025.12.18–2026.08.31`) | Baseline Paper (`$7/lot`) | `987` | `762` (`223W/539L`) | `29.27%` | `-$1,146.73` | `0.79` | `-$1.50` | `$1,368.04` |
| `p4_7_vwap_oos_paper` | OOS (`2026.09.01–2026.12.18`) | Baseline Paper (`$7/lot`) | `411` | `216` (`70W/146L`) | `32.41%` | `-$66.41` | `0.95` | `-$0.31` | `$305.97` |
| `p4_7_vwap_oos_broker` | OOS (`2026.09.01–2026.12.18`) | Baseline Demo Broker (`CTrade`) | `411` | `216` (`70W/146L`) | `32.41%` | `-$121.09` | `0.91` | `-$0.56` | `$343.70` |
| `p4_7_vwap_body_oos_paper` | OOS (`2026.09.01–2026.12.18`) | `+Body>=0.40` Filter (Paper) | `411` | `146` (`45W/101L`) | `30.82%` | `-$90.74` | `0.90` | `-$0.62` | `$224.89` |

### Key Research Diagnosis
- Paper vs Demo Broker parity is exact on signal timing (`411 / 216 / 195`, identical `70W / 146L = 32.41%` WR, `ReconcileDiff = 0.0000`). Small net difference (`-$66.41` Paper vs `-$121.09` Broker) reflects live demo tick fills & overnight broker swap (`0.01` lot) vs paper simulation.
- Adding the independent `Body/Range >= 0.40` confirmation filter cut trades (`216 -> 146`) and lowered DD (`$305.97 -> $224.89`), but did **not** raise win rate above the `1:2` breakeven threshold (`33.3%` before costs).
- **Recommendation**: Keep disabled on real money (`EXEC_PAPER_TRADING = 0`, `AllowRealAccountExecution = false`). Future independent experiments should test H1/M15 trend alignment, session-open avoidance during early low-bar VWAP noise (`VWAPMinWarmupBars >= 12`), and trailing/ATR-adjusted SL ratios.
