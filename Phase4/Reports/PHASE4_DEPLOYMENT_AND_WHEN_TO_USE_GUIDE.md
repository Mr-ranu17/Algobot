# Phase 4 Deployment & Strategy Guide: `XAUUSD_EMA50_Phase4EA` + `XAUUSD_VWAP9EMA_EA`

## 1. Current Status of All 3 Phase 4 Expert Advisors

| EA | MagicNumber | Status | 12M Real-Tick Verification (`Model=4`) | Default Execution Lock |
|---|---:|---|---|---|
| **[XAUUSD_EMA50_Phase4EA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_EMA50_Phase4EA.mq5)** | `410000` | **ACTIVE — Primary Strategy** | **Preset 1 (`0.03` lot/opp)**: `+$1,571.13` IS / `+$963.13` OOS Paper (`60.99%` WR, `PF 1.51`) & `+$1,800.72` IS / `+$1,005.27` OOS Broker | `EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution=false` |
| **[XAUUSD_VWAP9EMA_EA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_VWAP9EMA_EA.mq5)** | `430000` | **ACTIVE — Overlap Session Companion** | **Preset 1 (`PositionsPerSignal=3` / `0.03` lot)**: `+$516.87` IS (`PF 1.14`) + `+$117.10` OOS Paper (`+$132.12` OOS Broker, `PF 1.13`) | `EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution=false` |
| **[XAUUSD_QuickScalpingEA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_QuickScalpingEA.mq5)** | `420000` | **ON HOLD / UNDER DEVELOPMENT** | All tested M1/M5/Session/LIFO configs remained net negative (`PF 0.41–0.89`) | Paper research only — **DO NOT attach to Broker/Live** |

**Post-Edit Verification (`verify_phase4_production_pair.py`)**:
- All 6 Phase 4 binaries compiled cleanly (`0 errors, 0 warnings`).
- `TestPhase4Core`: `22/22 PASS` | `TestPhase4_4Integration`: `23/23 PASS` | `TestPhase4_7CrossEA`: `7/7 PASS`.

---

## 2. EA 1 (`XAUUSD_EMA50_Phase4EA`) — Individual, Hybrid, Manual & News Controls
- **Account Type**: XAUUSD **Hedge Account** required (`ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`).
- **Default Trade Group**: `3` trades per accepted signal (`LotSizePerTrade * 3`, sliding `MaxSimultaneousGroups = 3` — 4th rejects only while all 3 slots are open).
- **`TradingProfile` Dropdown (1-Click Mode Switch)**:
  - **`0` (`PROFILE_CUSTOM_MANUAL`)**: Full manual control over all Session, Liquidity, Lot & R:R inputs.
  - **`1` (`PROFILE_INDIVIDUAL_24H`)**: Classic 24h Preset 1..12 (`+$1,571 IS / +$963 OOS` Paper; `+$1,800 IS / +$1,005 OOS` Broker).
  - **`2` (`PROFILE_INDIVIDUAL_EXCLUDE_LONDON` — Default Best #1)**: Excludes `10:00–14:59 EET` (`13:30–18:29 IST`) chop (`+$1,837 IS / +$1,126 OOS` Paper; `+$2,050 IS / +$1,163 OOS` Broker, `PF 1.75` OOS!).
  - **`3` (`PROFILE_HYBRID_LONDON_SWEEP` — Best #2 Hybrid)**: Normal `0.75` outside London + switches automatically inside `10:00–14:59 EET` to `EMA50 + Stop-Sweep @ 1.50 R:R` and returns to Normal `15:00+ EET` (`+$1,870 IS / +$1,073 OOS` Paper; `+$2,089 IS / +$1,112 OOS` Broker).
  - **`4` (`PROFILE_HYBRID_PURE_SWEEP`)**: Normal `0.75` + Pure Stop-Sweep Reversals (`1.50 R:R`) during `10:00–14:59 EET` (`902` groups/yr).
- **Manual Lot, R:R & News Pause Controls**:
  - **Change Lot Size Anytime**: Adjust `LotSizePerTrade` (`0.01`, `0.02`, `0.05`, etc.) directly — never overridden by any preset.
  - **Change R:R Anytime**: Set `UseCustomManualRR = true` and type your custom `RiskRewardRatio` (and `LiquidityRegimeRR` in Hybrid mode) even while keeping Preset 1's proven filters!
  - **Pause During High-Impact News**: Set `EnableTrading = false` (`F7 -> Inputs`) right before news (or turn off Algo Trading only if no open trades need managing — `EnableTrading = false` is safer because **it pauses new trades while continuing to manage/close already-open positions**, then flip `EnableTrading = true` after news!).
- **Recommended `ExperimentPreset` Options (`1..12` or `0`)**:
  - **`1` (`P3_PRESET_SCALP_A35_B15` — Default)**: Balanced everyday M5 trend-scalp (`60.99%`–`63.33%` OOS WR).
  - **`2` (`P3_PRESET_SCALP_R125`)**: Highest selectivity (`>= 1.25x ATR` candles).
  - **`4` / `5`**: Higher R:R (`1:0.90` / `1:1.50`).

---

## 3. EA 2 (`XAUUSD_VWAP9EMA_EA`) — Presets & When to Use
- **Strategy Rule**: Completed-candle `EMA9` cross vs London-anchored Session VWAP (`EMA9 > VWAP` -> BUY, `EMA9 < VWAP` -> SELL, initial crossover without waiting for pullback in Presets 1 & 2).
- **Presets (`StrategyPreset` dropdown)**:
  - **`1` (`VWAP_PRESET_LON10_OVL_ATR5_RR20` — Default)**:
    - Anchors VWAP at London Open (`VWAPResetHour = 10` EET), trades **only during London/NY Overlap (`15:00–19:00 EET` ≈ `18:30–22:30 IST`)**, requires `ATR14 >= $5.00`, `SL = 1.5 * ATR14`, `TP = 1:2`.
    - Verified `+$172.26` IS + `+$39.03` OOS Paper (`+$44.04` Broker) at `PositionsPerSignal=1`; **`+$516.87` IS + `+$117.10` OOS Paper (`+$132.12` Broker) at `PositionsPerSignal=3`**.
  - **`2` (`VWAP_PRESET_LON10_OVL_ATR5_RR15`)**: Same filters with `1:1.50` R:R (`~45.9%` IS / `38.5%` OOS WR, lower drawdown).
  - **`3` (`VWAP_PRESET_LON10_OVL_ATR5_PB15`)**: Adds `15%` pullback retracement confirmation before entry.
  - **`4` (`VWAP_PRESET_BASE_24X7`)**: Original unfiltered midnight-reset `24/7` baseline (research reference only).
  - **`0` (`VWAP_PRESET_CUSTOM`)**: Full manual parameter override; preset [VWAP9_LondonAnchor_Overlap_ATR5.set](file:///d:/algobot/Phase4/Config/VWAP9_LondonAnchor_Overlap_ATR5.set) also saved.

---

## 4. Step-by-Step Deployment Setup (Individual or Combined on MT5)

### Stage A — Internal Paper Testing (Live or Demo Chart, Zero Real Orders)
1. Open **Chart 1 (`XAUUSD, M5`)** -> attach `Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5` (`ExecutionMode = EXEC_PAPER_TRADING`, `AllowRealAccountExecution = false`, `MagicNumber = 410000`, `ExperimentPreset = 1`).
2. *(Optional for Combined Portfolio)* Open **Chart 2 (`XAUUSD, M5`)** -> attach `Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5` (`ExecutionMode = EXEC_PAPER_TRADING`, `AllowRealAccountExecution = false`, `MagicNumber = 430000`, `StrategyPreset = 1`, `PositionsPerSignal = 1` or `3`).
3. Verify on-chart dashboards show `ON (Paper ...)` and `CSV` logs write cleanly under `MQL5\Files\XAUUSD_Phase4\`.

### Stage B — MT5 Demo Account Forward Testing (`EXEC_BROKER_ORDERS`)
1. Confirm MT5 Demo account is **Hedge Mode** (`Account Info -> Hedge`).
2. Enable **Algo Trading** in MT5 top toolbar.
3. On both EAs set:
   - `ExecutionMode = EXEC_BROKER_ORDERS (1)`
   - Keep `AllowRealAccountExecution = false` (Demo execution automatically works with the safety lock false; live real accounts remain blocked!).
   - **Combined Safety (if running BOTH EAs together)**: On BOTH EAs enable:
     - `EnableSharedCrossEARiskCap = true`
     - `MaxSharedAccountOpenRiskMoney = 150.0` (or your chosen combined open-SL dollar limit across `410000` + `430000`).
     - Each EA tracks only its own MagicNumber (`410000` vs `430000`) and rejects new entries cleanly if combined open risk exceeds the cap, without ever closing the other EA's trades.
4. Observe Demo forward results for **2–4 weeks** and reconcile MT5 History vs `trades.csv` / `opportunities.csv` before ever considering real-account allocation.
