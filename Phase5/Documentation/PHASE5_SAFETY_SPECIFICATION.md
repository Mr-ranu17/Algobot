# PHASE 5 SAFETY SPECIFICATION

**Classification:** Mandatory Pre-Execution Controls  
**Scope:** `XAUUSD_EMA50_Phase5EA.mq5`, `XAUUSD_VWAP9EMA_Phase5EA.mq5`, and Shared Core (`Phase5/Include/`)

---

## 1. Hardcoded Default Safety Locks

1. **`ExecutionMode = EXEC_PAPER_TRADING (0)`**: Hardcoded source default in every Phase 5 `.mq5` file. No broker order pathway (`CTrade`) is reachable in Paper mode.
2. **`AllowRealAccountExecution = false`**: Hardcoded source default in every Phase 5 `.mq5` file and `.set` config.
3. **`RequireDemoAccountOnly = true`**: Phase 5 enforcement lock. Blocks `ACCOUNT_TRADE_MODE_REAL` even if `AllowRealAccountExecution` were manually toggled, ensuring Phase 5 binaries remain strictly Demo/Paper safe.
4. **Quick Scalping Exclusion (`Magic 420000`)**: Excluded from Phase 5 `Experts/` and `.set` configs (`DEVELOPMENT HOLD`).

---

## 2. Pre-Order & Startup Validation Chain

Before startup recovery allows new trades OR before `CBrokerExecutionEngine::OpenGroup()` submits any order:

1. **Account Trade Mode**: Must equal `ACCOUNT_TRADE_MODE_DEMO`. Real (`ACCOUNT_TRADE_MODE_REAL`) and Contest are rejected.
2. **Account Margin Mode**: Must equal `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`. Netting and Exchange accounts are rejected immediately.
3. **Permissions**:
   - `TERMINAL_TRADE_ALLOWED == true`
   - `ACCOUNT_TRADE_ALLOWED == true`
   - `MQL_TRADE_ALLOWED == true`
   (Strategy Tester paper checks remain isolated from terminal live AlgoTrading button.)
4. **Symbol & Trade Mode**: `SYMBOL_TRADE_MODE == SYMBOL_TRADE_MODE_FULL`.
5. **Volume Normalization & Cap**: Clamp against `SYMBOL_VOLUME_MIN`, `SYMBOL_VOLUME_MAX`, `SYMBOL_VOLUME_STEP`, `SYMBOL_VOLUME_LIMIT`. Never silently scale UP a lot size to satisfy `VOLUME_MIN` if doing so violates planned monetary risk.
6. **Aggregate Batch Margin Check (`OrderCalcMargin`)**: Sum required margin for all trades in the proposed group (`3` trades for EMA50; `1+` for VWAP9EMA) + enforce `MinFreeMarginReserveMoney` & `MinFreeMarginReservePct`.
7. **Broker Stop & Freeze Validation**: Enforce `SYMBOL_TRADE_STOPS_LEVEL`, `SYMBOL_TRADE_FREEZE_LEVEL`, `SYMBOL_TRADE_TICK_SIZE`. Never widen protective SL to satisfy minimum stop distance; reject the group instead.
8. **Spread Guard**: Demo presets enforce `MaxAllowedSpreadPoints = 50.0` (EMA50) and `35.0` (VWAP9EMA) to block extreme news/rollover spread spikes while permitting normal `22-25 pt` execution conditions.
9. **Ownership & Isolation**: Manage strictly `_Symbol == Symbol()` AND `POSITION_MAGIC == MagicNumber`. Never touch unrelated manual trades or peer EA positions.

---

## 3. Non-Destructive Operations Policy

- Zero modifications to `Phase1/`, `Phase2/`, `Phase3/`, or original `Phase4/`.
- `LiveCanaryGuard.mqh` (empty Phase 6 placeholder) cleanly removed from `Phase5/Include/Risk/` and deferred to Phase 6.
- All automated tests run first in isolated unit harnesses and MT5 Strategy Tester (`MetaQuotes-Demo` Hedge environment) before any live Demo chart attachment.
