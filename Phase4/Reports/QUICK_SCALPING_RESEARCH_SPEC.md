# Quick Scalping Strategy — Research Specification & Evaluation Report (`Phase 4`)

**EA Entrypoint**: `d:\algobot\Phase4\Experts\XAUUSD_QuickScalpingEA.mq5`  
**Strategy Modules**: `QuickScalpingSignal.mqh`, `BasketManager.mqh`  
**MagicNumber Namespace**: `420000` (`P4_MAGIC_SCALPING_DEFAULT`)  
**Status**: **EXPERIMENTAL / NEGATIVE EXPECTANCY ON BASELINE — DO NOT DEPLOY ON REAL ACCOUNT**

---

## 1. Independent Signal Hypothesis (`QuickScalpingSignal.mqh`)
Evaluated strictly on **completed candles only** (`Bar >= 1`, anti-duplicate `m_lastEvaluatedM1BarTime`, zero Bar `0` lookahead):
1. **Directional Bias (`PERIOD_M5`)**:
   - **Bullish Bias**: `EMA9_M5[1] > EMA21_M5[1]` **AND** `Close_M5[1] > EMA9_M5[1]`
   - **Bearish Bias**: `EMA9_M5[1] < EMA21_M5[1]` **AND** `Close_M5[1] < EMA9_M5[1]`
2. **Entry Setup (`PERIOD_M1`)**:
   - **Pullback Touch**: Prior M1 bar (`[2]`) pulled back to/past `M1_EMA9[2]` OR current completed M1 bar (`[1]`) wicked within `M1PullbackTouchATRMult * M1_ATR14` of `M1_EMA9[1]`.
   - **Momentum Reclaim**: Completed M1 bar `[1]` closes strongly in the bias direction (`Close[1] > Open[1]`, `Close[1] > M1_EMA9[1]`, `Close[1] > Close[2]`, `Body/Range >= MinM1BodyRatio` for BUY; exact inverse for SELL).
3. **Volatility, Cost & Cooldown Gates**:
   - `M1_ATR14 >= MinM1ATRPrice` (`$0.40` default)
   - `CurrentSpread <= MaxAllowedSpreadPoints` (`35.0` pts default)
   - `BasketNetProfitTargetMoney > EstimatedCost (Spread + Commission)` (strict pre-entry gate)
   - `CooldownMinutesAfterBasket = 3`, `MaxBatchesPerDay = 12`, `AllowSimultaneousOpposite = false`.

---

## 2. Fixed Basket Risk Budget Allocation (`BasketManager.mqh`)
- Supports **`MinTradesPerBatch = 3`** through **`MaxTradesPerBatch = 8`** (`TradesPerBatch = 3` default).
- Rather than multiplying risk by `TradesPerBatch`, `BuildBasketPlan()` computes `1.00`-lot protective SL risk at `Max(MinProtectiveSLPrice, ProtectiveSL_ATRMult * M1_ATR)`, divides `TotalBasketRiskBudgetMoney / OneLotRisk / TradesPerBatch`, and **floors** per-trade volume to `SYMBOL_VOLUME_STEP`.
- If floored lot drops below `SYMBOL_VOLUME_MIN` (`0.01`), the batch is **rejected** rather than silently bumping risk (`1,156` volatile-ATR OOS rejections logged when testing `TradesPerBatch = 5` on a `$30` budget).
- Baskets exit immediately when net floating P/L hits `+BasketNetProfitTargetMoney` (`BASKET_TP`), `-MaxBasketLossMoney` (`BASKET_SL`), individual server/paper protective SL (`SL`), `TIMEOUT` (`MaxBasketHoldMinutes = 15`), or explicit manual `EMERGENCY` close.

---

## 3. Baseline Historical Performance (`Model=4` Real Ticks, XAUUSD M1)

| Run ID | Split / Window | Mode / Batch | Total Signals | Accepted Baskets | Win Rate | Net P/L | PF | Expectancy | MaxDD |
|---|---|---|---|---|---|---|---|---|---|
| `p4_7_scalp_b3_is_paper` | IS (`2025.12.18–2026.08.31`) | Paper (`$7/lot`, `3` legs) | `32,499` | `2,100` (`1499W/601L`) | `71.38%` | `-$1,895.55` | `0.84` | `-$0.90` | `$1,993.74` |
| `p4_7_scalp_b3_oos_paper` | OOS (`2026.09.01–2026.12.18`) | Paper (`$7/lot`, `3` legs) | `13,621` | `936` (`658W/278L`) | `70.30%` | `-$1,197.78` | `0.78` | `-$1.28` | `$1,371.54` |
| `p4_7_scalp_b3_oos_broker` | OOS (`2026.09.01–2026.12.18`) | Demo Broker (`3` legs) | `13,621` | `936` (`664W/271L/1BE`) | `70.94%` | `-$1,128.00` | `0.79` | `-$1.21` | `$1,303.86` |
| `p4_7_scalp_b5_oos_paper` | OOS (`2026.09.01–2026.12.18`) | Paper (`$7/lot`, `5` legs) | `13,621` | `934` (`639W/295L`) | `68.42%` | `-$1,873.90` | `0.69` | `-$2.01` | `$1,995.85` |

### Key Research Diagnosis
- Execution engine, `BASKET_TP`, individual protective `SL`, `TIMEOUT`, fixed `$30` risk budget splitting, and `ReconcileDiff = 0.0000` work cleanly.
- **Why baseline lost money**: High win rate (`70.3%–71.4%`) was overwhelmed by asymmetric payoff (`+$6` net target vs up to `-$35` loss + `~48,800` individual round-trip spreads/commissions across IS+OOS). Splitting into `5` trades instead of `3` increased transaction costs and frequency of protective SL hits (`PF` dropped `0.78 -> 0.69`).
- **Recommendation**: Keep disabled on real money (`EXEC_PAPER_TRADING = 0`, `AllowRealAccountExecution = false`). Future research should test higher reward-to-risk basket targets (`>= 1:1`), M15/H1 trend alignment, and tighter spread-to-ATR ratios.
