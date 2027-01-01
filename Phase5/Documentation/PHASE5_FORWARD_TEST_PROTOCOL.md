# PHASE 5 DEMO FORWARD TEST PROTOCOL (2-4 WEEKS)

## 1. Purpose

This protocol governs the live MetaTrader 5 **Demo** forward test for the two active EAs after Technical Acceptance passes.

- **EA 1 (Magic 410000):** `XAUUSD_EMA50_Phase5EA` (`Config/EMA50_Phase5_Demo.set`) — Individual Exclude London (`10:00-14:59` EET) or separate chart test for Hybrid (`TradingProfile=3`).
- **EA 2 (Magic 430000):** `XAUUSD_VWAP9EMA_Phase5EA` (`Config/VWAP9EMA_Phase5_Demo.set`) — `StrategyPreset = 1` (London 10:00 VWAP, Overlap `15:00-19:00` EET, ATR >= $5, RR `1:2`).
- **Excluded:** `XAUUSD_QuickScalpingEA` (`Magic 420000`) MUST NOT be attached.

---

## 2. Chart Attachment Steps

1. Confirm MT5 is logged into a **Demo Hedge Account** (e.g. `MetaQuotes-Demo`, NOT a Real account).
2. Run `Scripts/ValidatePhase5Environment.ps1` to snapshot symbol specs, server time offset, and DST status.
3. Open **two separate `XAUUSD M5` charts**:
   - Chart 1: Attach `Experts\Phase5\XAUUSD_EMA50_Phase5EA`, load `EMA50_Phase5_Demo.set`.
   - Chart 2: Attach `Experts\Phase5\XAUUSD_VWAP9EMA_Phase5EA`, load `VWAP9EMA_Phase5_Demo.set`.
4. Confirm Dashboard shows:
   - `Mode: DEMO BROKER (MT5 ORDERS)`
   - `EA Status: ON (Monitoring)`
   - Independent Magic Numbers (`410000` vs `430000`).
5. Enable terminal **Algo Trading** only after confirming Demo account status.

---

## 3. Execution Stages (Minimum 2-4 Weeks)

- **Week 1 (Independent Verification):** Monitor clean signal timing, spread guard rejections (`<=50 pts` / `<=35 pts`), and `execution_quality.csv` rows. Perform controlled Demo restart tests (R1-R8).
- **Weeks 2-4 (Combined Portfolio Operation):** Run both EAs simultaneously with `EnableSharedCrossEARiskCap = true` (`MaxSharedAccountOpenRiskMoney = 200.0`) to observe portfolio protection and spread distribution (`<=25 pt` vs `>25 pt`).
- **High-Impact News Protocol:** User may toggle `EnableTrading = false` prior to major releases (`NFP`, `CPI`, `FOMC`) without terminating open trade management.

---

## 4. Data Collection & Reporting

Run weekly:
```powershell
powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\CollectForwardTestData.ps1
powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\GeneratePhase5Report.ps1
```
Do not declare strategy readiness until at least 2-4 weeks of live Demo records are collected and audited against `PHASE5_ACCEPTANCE_CRITERIA.md`.
