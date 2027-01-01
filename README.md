# XAUUSD EMA50 Algorithmic Trading Bot — Phase 1 (Paper Trading EA)

An MQL5 Expert Advisor for MetaTrader 5 (`MT5`) that detects **EMA 50 crossover** opportunities on `XAUUSD` (`M5`), simulates **3-trade opportunity groups** through an internal paper-trading engine (without sending any real broker orders), computes **dynamic candle-range Stop Loss buffers** and **1:3 Risk/Reward Take Profits**, enforces **optional maximum group monetary risk**, and halts new entries after **3 consecutive losing opportunity groups**.

---

## Project Structure

```text
d:\algobot\
├── Experts/
│   └── XAUUSD_EMA50_PaperEA.mq5      # Main MT5 Expert Advisor entrypoint
├── Include/
│   ├── EMAIndicator.mqh              # MT5 built-in iMA() EMA 50 wrapper & history checks
│   ├── CrossoverSignal.mqh           # Completed-candle (Bar 2 & Bar 1) crossover detection
│   ├── DynamicStopLoss.mqh           # Reusable dynamic candle-range buffer SL & 1:3 TP math
│   ├── RiskManager.mqh               # Broker-spec lot validation & OrderCalcProfit() risk checks
│   ├── PaperTradingEngine.mqh        # Internal simulated position engine (zero OrderSend calls)
│   ├── TradeGroupManager.mqh         # 3-trade group lifecycle & consecutive-loss stop guard
│   ├── PerformanceTracker.mqh        # Statistics, drawdown, and trade/group P/L reconciliation
│   ├── PersistenceManager.mqh        # CSV audit logs & terminal-restart state persistence
│   └── Dashboard.mqh                 # Native MQL5 on-chart status panel & signal markers
└── README.md
```

---

## Trading & Risk Rules Implemented (Phase 1)

1. **Indicator**: MT5 built-in `iMA(_Symbol, Timeframe, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE)` (default `EMA 50` on `PERIOD_M5`).
2. **Completed-Candle Crossover (No Pullback Logic, No Bar 0 Look-Ahead)**:
   - Evaluated **once per newly completed M5 bar** (`Bar 1` = latest completed, `Bar 2` = previous completed).
   - **BUY**: `Bar2.Close <= Bar2.EMA50` AND `Bar1.Close > Bar1.EMA50`.
   - **SELL**: `Bar2.Close >= Bar2.EMA50` AND `Bar1.Close < Bar1.EMA50`.
3. **3-Trade Simulated Group**:
   - Every accepted crossover opens `TradesPerOpportunity` (default `3`) simulated trades of `LotSizePerTrade` (`0.01` lot each, `0.03` lot total) at the first available valid market price (`Ask` for BUY, `Bid` for SELL) after confirmation.
   - Creation is atomic: if any validation or risk check fails, **0 trades** are created and the opportunity is logged as `REJECTED`.
4. **Dynamic Candle-Range Stop Loss Buffer**:
   - `DynamicBuffer = (CrossoverCandleHigh - CrossoverCandleLow) * (DynamicBufferPercent / 100.0)` (normalized to broker tick size/digits, minimum 1 tick for positive non-zero candle ranges).
   - **BUY SL**: `CrossoverCandleLow - DynamicBuffer`.
   - **SELL SL**: `CrossoverCandleHigh + DynamicBuffer`.
5. **1:3 Risk/Reward Take Profit**:
   - **BUY TP**: `EntryPrice + RiskRewardRatio * (EntryPrice - StopLoss)`.
   - **SELL TP**: `EntryPrice - RiskRewardRatio * (StopLoss - EntryPrice)`.
6. **Broker-Accurate Monetary Risk**:
   - Uses MQL5 `OrderCalcProfit()` (with `SYMBOL_TRADE_TICK_VALUE_LOSS` / `SYMBOL_TRADE_TICK_SIZE` fallback) to compute exact monetary risk in the account currency.
   - Optional `EnableMaximumGroupRisk` rejects the entire 3-trade group if total planned loss exceeds `MaximumGroupRiskMoney`.
7. **Consecutive Losing Group Protection**:
   - Groups finalize only after all 3 simulated trades close.
   - Net group P/L `< 0` increments consecutive loss count; `> 0` resets consecutive loss count to `0`; exact `0` (breakeven) neither increments nor resets.
   - Reaching `MaximumConsecutiveLosingGroups` (`3`) stops new entry generation while continuing to monitor existing open simulated trades.
   - State persists across terminal restarts; resuming after a 3-loss stop requires manually restarting/re-applying the EA with `ResetConsecutiveLossStop = true`.

---

## EA Input Parameters

| Parameter | Default | Description |
|---|---:|---|
| `EnablePaperTrading` | `true` | Turns the paper-trading entry engine ON/OFF |
| `EnableTrading` | `true` | Allows/pauses generating new simulated opportunities |
| `Timeframe` | `PERIOD_M5` | Chart timeframe for EMA 50 and crossover candles |
| `EMAPeriod` | `50` | Built-in EMA period |
| `LotSizePerTrade` | `0.01` | Lot size per simulated trade |
| `TradesPerOpportunity` | `3` | Number of simulated trades opened per crossover |
| `RiskRewardRatio` | `3.0` | Take Profit risk-reward multiple |
| `DynamicBufferPercent` | `10.0` | Unoptimized placeholder % of crossover candle H-L range; sweep in Strategy Tester |
| `AllowOverlappingGroups` | `false` | When `false`, limits exposure to 1 active 3-trade group at a time (recommended to prevent whipsaw stacking) |
| `EnableMaximumGroupRisk` | `false` | Enables/disables the maximum planned monetary risk cap per group |
| `MaximumGroupRiskMoney` | `50.0` | Maximum allowed planned monetary loss per group (account currency) |
| `MaximumConsecutiveLosingGroups` | `3` | Consecutive losing groups before stopping new entries |
| `ResetConsecutiveLossStop` | `false` | Set to `true` on manual restart to clear the 3-loss stop, then set back to `false` |
| `CommissionPerLotRoundTrip` | `0.0` | Optional estimated round-trip commission per `1.00` lot in account currency |

---

## Installation & Compilation in MetaEditor / MT5

> **Environment Note**: MetaEditor / MT5 was not installed in the build environment where these files were authored, so compilation and Strategy Tester execution must be run locally inside your MT5 installation.

1. Open **MetaTrader 5** -> `File` -> `Open Data Folder`.
2. Navigate to `MQL5\`.
3. Copy `Experts\XAUUSD_EMA50_PaperEA.mq5` into `<MT5 Data Folder>\MQL5\Experts\`.
4. Copy all `.mqh` files from `Include\` into `<MT5 Data Folder>\MQL5\Include\`.
5. Open **MetaEditor** (press `F4` in MT5).
6. Open `MQL5\Experts\XAUUSD_EMA50_PaperEA.mq5` and click **Compile** (`F7`).
7. Confirm `0 errors, 0 warnings` in the MetaEditor Errors tab.

---

## Testing Instructions (Strategy Tester & Demo Forward Testing)

### 1. Strategy Tester Verification
1. Open **Strategy Tester** (`Ctrl+R` in MT5).
2. Select `XAUUSD_EMA50_PaperEA`.
3. Set Symbol to your broker's gold symbol (e.g., `XAUUSD`), Timeframe to `M5`.
4. Set **Modeling** to **Every tick based on real ticks** (recommended) or **Every tick**.
5. Run with **Visual mode** enabled to verify:
   - BUY/SELL arrows appear only after candle close (never mid-candle on Bar 0).
   - No duplicate opportunities appear on the same bar.
   - Dashboard shows `Open Sim Pos: 3` per accepted opportunity and increments `Closed SimPos` by 3 as trades exit.
6. Test parameter sweeps for `DynamicBufferPercent` (e.g. `5`, `10`, `15`, `20`, `25`), and test `EnableMaximumGroupRisk = true` with a tight `MaximumGroupRiskMoney` to confirm oversized candles are rejected atomically.
7. Check the **Journal** tab after the test completes for the `OnTester()` reconciliation summary (`Reconciliation Diff (T-G)` should be `0.0000` when all groups have closed).

### 2. Inspecting Logs & Persistence Files
Logs are written inside the MT5 Data Folder (or Tester Agent `MQL5\Files\` during backtests):
```text
MQL5\Files\XAUUSD_EMA50_Paper\<Symbol>_<Timeframe>\
├── opportunities.csv   # Full 22-column opportunity audit trail (accepted finalized & rejected)
├── trades.csv          # Individual simulated trade entries, exits, spreads, commissions & P/L
├── events.csv          # Chronological lifecycle events (INIT, SIGNAL, GROUP_OPENED, TRADE_CLOSED, etc.)
└── state.dat           # Crash/restart state snapshot (non-tester mode only)
```

### 3. Demo Account Restart Test
1. Attach `XAUUSD_EMA50_PaperEA` to a live demo `XAUUSD` `M5` chart.
2. After at least one signal or state change, close and reopen MT5.
3. Verify the dashboard restores `Loss Streak`, statistics, and any open simulated positions without re-entering the already-evaluated bar.
4. If stopped by 3 consecutive losing groups, restart/re-open EA properties, set `ResetConsecutiveLossStop = true` -> click OK -> then set `ResetConsecutiveLossStop = false`.

---

## Known Limitations (Phase 1)

- **No Live Order Execution**: Real broker orders (`OrderSend`, `CTrade`) are intentionally excluded in Phase 1.
- **OHLC / Open-Prices Modeling Caveat**: In Strategy Tester **"Open prices only"** mode, MT5 does not generate intra-bar High/Low ticks, so intra-bar SL/TP hits are not triggered until an available tick reaches those levels. Always use **"Every tick based on real ticks"** or **"Every tick"** for accurate simulation.
- **SL/TP Ambiguity Tie-Breaker**: If both SL and TP thresholds appear breached on the same tick/synthetic bar transition, the engine conservatively evaluates **Stop Loss before Take Profit**, and simulates exits at the exact `SL` / `TP` levels.
- **Broker Commission & Swap**: `SymbolInfoDouble()` does not expose account-specific commission schedules or dynamic swaps uniformly across brokers; spread is captured automatically from `Bid`/`Ask` ticks, while commission can be approximated via `CommissionPerLotRoundTrip` (swap is not simulated in Phase 1).
- **Dashboard Object Cleanup**: Removing the EA (`REASON_REMOVE`) deletes chart markers; changing timeframes (`REASON_CHARTCHANGE`) preserves existing markers while refreshing the status panel.
