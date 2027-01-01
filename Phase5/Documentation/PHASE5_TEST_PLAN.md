# PHASE 5 VALIDATION & TEST PLAN

## 1. Automated Verification Suites (`Phase5/Tests/`)

All 5 automated `.mq5` suites compile with `MetaEditor64.exe` (`0 errors, 0 warnings`) and emit machine-readable logs + CSV reports into `Phase5/Reports/AutomatedTests/`:

| Test Suite | Coverage | Verification Focus |
|---|---|---|
| `TestPhase5Safety.mq5` | AccountSafetyGuard, MarginManager, StopLevelValidator, RiskManager | Paper mode default lock, Real account blocked under `RequireDemoAccountOnly=true` & `AllowRealAccountExecution=false`, Netting/Exchange rejection, insufficient margin block, invalid SL/TP block, `VOLUME_MIN` overflow guard |
| `TestPhase5Execution.mq5` | BrokerExecutionEngine latency, slippage math, R5 & R8 state updates | Microsecond latency bounds, BUY/SELL signed & adverse slippage math (`ActualFill - ExpectedExecutable`), raw retcode storage, R5 partial-close volume/PL update, R8 external SL/TP sync without overwrite |
| `TestPhase5Recovery.mq5` | R1-R8 Recovery & PersistenceManager | R1 clean empty restart, R2 single 3-trade group recovery, R3 multi-group recovery, R4 offline manual close, R5 partial close reconciliation, R6 partial fill volume tracking, R7 pending flag clear on reconnect, R8 external SL/TP sync |
| `TestPhase5CrossEA.mq5` | Cross-EA Shared PortfolioRiskManager | `410000` (EMA50) + `430000` (VWAP9EMA) shared cap enforcement, no cross-EA management/closure, unrelated Magic `999999` non-interference |
| `TestPhase5Reporting.mq5` | CSVLogger, PerformanceTracker slippage quantiles, Group reconciliation | `XAUUSD_Phase5` directory isolation, `execution_quality.csv` schema, Median/P90/P95/Max slippage computation, group vs sum-of-trades P/L reconciliation (`diff = 0.00`) |

---

## 2. MT5 Strategy Tester Demo-Broker Execution Validation

Using `terminal64.exe` on `MetaQuotes-Demo` (`XAUUSD`, `Model=4` real ticks) to validate actual end-to-end compiled `.ex5` execution telemetry (`EXEC_BROKER_ORDERS` inside Tester Hedge Demo account simulation):

1. **EMA50 Individual (`TradingProfile=2`)**: Validate 3-trade group execution, `execution_quality.csv` capture, max 50 pt spread guard, restart persistence.
2. **EMA50 Hybrid (`TradingProfile=3`)**: Validate London sweep regime transition (`10:00-14:59` EET at `1.50` RR) and return to Normal (`0.75` RR).
3. **VWAP + 9 EMA (`StrategyPreset=1`)**: Validate London 10:00 VWAP reset, `15:00-19:00` overlap filter, ATR >= $5, RR 1:2, max 35 pt spread guard.
4. **Live Environment Check (`ValidatePhase5Environment.ps1`)**: Capture broker server, Hedge mode, symbol contract/tick/stops specifications, UTC/Server/Local offsets, and DST offset checks.

---

## 3. Honest Status Classification

- **Technical Acceptance Gates** (Compile, Safety, Recovery R1-R8, Cross-EA, Execution Telemetry, MT5 Environment): Tested and verified immediately from actual outputs.
- **Strategy Forward Acceptance Gate** (2-4 weeks live Demo forward stability): Explicitly reported as **`INCONCLUSIVE / PENDING FORWARD DATA`** until live Demo sample accumulates over 2-4 weeks on the user's running MT5 terminal.
