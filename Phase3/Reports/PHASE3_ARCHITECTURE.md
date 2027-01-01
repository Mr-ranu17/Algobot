# Phase 3 Software Architecture Document

**Directory**: `d:\algobot\Phase3\`  
**Primary EA**: `d:\algobot\Phase3\Experts\XAUUSD_EMA50_Phase3EA.mq5`

---

## 1. Module Layout

```text
Phase3/
├── Experts/
│   └── XAUUSD_EMA50_Phase3EA.mq5       # Orchestrator EA (zero OrderSend/CTrade calls)
├── Include/
│   ├── ExperimentConfig.mqh            # Experiment enums & effective parameter resolution
│   ├── EMAIndicator.mqh                # MT5 iMA() EMA 50 wrapper + readiness verification
│   ├── CrossoverSignal.mqh             # Completed-candle (Bar 2 & Bar 1) crossover detection
│   ├── DynamicStopLoss.mqh             # Structural candle-range buffer SL + 1:3 R:R TP math
│   ├── CandleQualityFilter.mqh         # Body/Range ratio & ATR-normalized candle range filters
│   ├── VolatilityFilter.mqh            # iATR() regime, EMA-extension, and max candle-risk checks
│   ├── TrendFilter.mqh                 # Multi-bar M5 EMA50 slope & M15 EMA50 alignment
│   ├── PullbackEntry.mqh               # Exact Phase 2 retracement state machine + explicit expiry/cancel
│   ├── RiskManager.mqh                 # Broker spec lot validation, OrderCalcProfit(), swap & slippage model
│   ├── PortfolioRiskManager.mqh        # Concurrency mode, portfolio open risk, daily loss, DD, candle caps
│   ├── PaperTradingEngine.mqh          # Simulated order book + conservative SL-before-TP tick evaluation
│   ├── TradeGroupManager.mqh           # 3-trade group accounting + loss-streak circuit breaker
│   ├── PerformanceTracker.mqh          # Floating/closed drawdown, gross/net/comm/swap, reconciliation
│   ├── PersistenceManager.mqh          # Restart-safe state serialization (VERSION=3)
│   ├── CSVLogger.mqh                   # Structured CSV audit writer (opportunities, trades, events)
│   └── Dashboard.mqh                   # On-chart panel & arrows (disabled in non-visual Strategy Tester)
├── Config/                             # .set / .ini experiment configurations
├── Backtests/                          # Strategy Tester outputs per experiment
├── Logs/                               # Tester logs and runtime verification logs
├── Reports/                            # Architecture, comparison, OOS, and final reports
└── Research/                           # Step 1/2 Audit & Spec, Python statistical analysis scripts
```

---

## 2. Safety & Correctness Guarantees

1. **Zero Live Execution**: Neither `XAUUSD_EMA50_Phase3EA.mq5` nor any header imports `<Trade\Trade.mqh>` or calls `OrderSend`, `PositionOpen`, `PositionClose`, or any async order API.
2. **Completed-Candle Signal Evaluation**: Signal detection starts strictly at `shift = 1` (`Bar 1` and `Bar 2`), guarded by `m_lastEvaluatedBarTime`. `Bar 0` is never inspected for crossover confirmation.
3. **Complete Opportunity Accounting**: Every crossover ID allocated produces **either** an accepted group finalized cleanly upon close **or** an explicit `REJECTED` row (including pullback timeout, SL invalidation before fill, superseding signal cancellation, portfolio cap rejection, daily loss cap, or circuit-breaker stop).
4. **Realistic Simulation Costs**:
   - **Spread**: Captured live from tick `Ask - Bid`.
   - **Commission**: Configurable round-trip per `1.00` lot (`$7.00` baseline).
   - **Slippage**: Configurable adverse entry/exit slippage (`SimulateSlippagePoints`, `0` baseline / `5` pts per side in cost-sensitivity stress test).
   - **Swap**: Simulated at broker daily rollover using `SYMBOL_SWAP_LONG`, `SYMBOL_SWAP_SHORT`, `SYMBOL_SWAP_MODE`, and `SYMBOL_SWAP_ROLLOVER3DAYS` when positions hold across server midnight.
5. **Dual Drawdown Tracking**: `PerformanceTracker` records both tick-level **Maximum Floating Drawdown** and **Maximum Closed-Equity Drawdown** (`Reconciliation Diff` verified identically to `0.0000`).
6. **Non-Visual Tester Speed Optimization**: `CDashboard` suppresses all chart object creation and `ChartRedraw()` when running inside non-visual Strategy Tester (`MQL_TESTER && !MQL_VISUAL_MODE`), preventing unnecessary UI overhead across `60M+` real ticks in `Model=4`.
