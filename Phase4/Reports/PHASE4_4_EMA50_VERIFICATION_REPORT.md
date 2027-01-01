# Phase 4.4 — EMA50 Dual-Mode Execution, Safety & Recovery Verification

**EA Verified**: `d:\algobot\Phase4\Experts\XAUUSD_EMA50_Phase4EA.mq5` (`0 errors, 0 warnings`)  
**Symbol / Tick Model**: `XAUUSD` (`MetaQuotes-Demo` Hedge) | `Model=4` (*Every tick based on real ticks*)  
**Default Safety Posture**: `ExecutionMode = EXEC_PAPER_TRADING (0)`, `AllowRealAccountExecution = false`, `MagicNumber = 410000`

---

## 1. Automated Unit & Integration Suites

| Suite | Scope | Result | Evidence |
|---|---|---|---|
| `TestPhase4Core.mq5` | Safety guard policy (Paper on Real/Netting, Real lock `false`/`true`, Netting & Exchange reject, Demo Hedge approve), Margin budget/reserve, `STOPS_LEVEL` & `FREEZE_LEVEL`, `SYMBOL_VOLUME_LIMIT` & no silent bump, Metadata `G123_T3` & Magic range, Paper open & Persistence v4 round-trip | **`22/22 PASS` (`0 FAIL`)** | [TestPhase4Core_agent.log](file:///d:/algobot/Phase4/Logs/TestPhase4Core_agent.log) |
| `TestPhase4_4Integration.mq5` | All `12` Phase 3 presets + `Custom 0` exact parameters, Live XAUUSD `OrderCalcMargin()` & `ValidateLive()`, 3-loss Circuit Breaker stop + Persistence v4 reload retaining daily baseline + Daily Loss halt after manual reset, Portfolio Risk cap block, Partial execution (`2/3` legs) group finalization | **`23/23 PASS` (`0 FAIL`)** | [agent.log](file:///d:/algobot/Phase4/Backtests/p4_4_integration/agent.log) |

---

## 2. Paper Mode vs. Broker Mode Execution Comparison (`2026.09.01 -> 2026.12.18`, Preset 1 Default)

| Metric | Phase 3 Baseline (`verify_optA_default_oos`) | Phase 4 Paper Mode (`p4_4_ema50_paper_oos`) | Phase 4 Demo Broker Mode (`p4_4_ema50_broker_oos`) |
|---|---|---|---|
| **Execution Path** | Internal Paper Engine | Internal Paper Engine (`0` broker deals) | Live `CTrade` Hedge Orders + `OnTradeTransaction` |
| **Total / Accepted / Rejected Opps** | `1750 / 182 / 1568` | `1750 / 182 / 1568` | `1750 / 182 / 1568` |
| **Groups Win / Loss / BE** | `111 / 71 / 0` (`60.99%` WR) | `111 / 71 / 0` (`60.99%` WR) | `111 / 71 / 0` (`60.99%` WR) |
| **Closed / Open Trades** | `546 / 0` | `546 / 0` | `546 / 0` |
| **Gross P/L** | `$1002.45` | `$1002.45` | `$1006.14` |
| **Commission** | `$38.22` (`$7/lot` simulated) | `$38.22` (`$7/lot` simulated) | `$0.00` (`MetaQuotes-Demo` `$0` commission) |
| **Overnight Swap** | `-$1.10` | `-$1.10` | `-$0.87` |
| **Total Net P/L** | **`+$963.13`** | **`+$963.13`** | **`+$1005.27`** |
| **Trade-vs-Group Diff** | `0.0000` | `0.0000` | `0.0000` |
| **Max Floating DD** | `$323.61` | `$323.61` | `$307.29` |
| **Max Closed DD** | `$292.17` | `$292.17` | `$275.73` |
| **MT5 Tester Final Balance** | `$3000.00` (unchanged) | `$3000.00` (unchanged) | **`$4005.27`** |

**Conclusion**:
- **Paper Mode Parity**: `XAUUSD_EMA50_Phase4EA` in `EXEC_PAPER_TRADING` matches Phase 3 **to the exact cent (`0.0000` difference)** and sends zero broker orders (`$3000.00` balance untouched).
- **Broker Mode Accuracy**: In `EXEC_BROKER_ORDERS`, all `182` accepted groups (`546` individual `0.01` lots with `G<id>_T1..T3` comments) executed identically through `CTrade` on the Demo Hedge Tester account (`Reconciliation Diff = 0.0000`). Note that `MetaQuotes-Demo` defaults commission to `$0.00`; on a live ECN broker charging `$7/lot` round-trip (`$38.22` across `5.46` lots), live net P/L would sit near Paper Mode (`~$967`).

---

## 3. Broker Safety, Circuit Breaker & Guard Tests

| Run | Configuration | Verified Behavior |
|---|---|---|
| `p4_4_ema50_broker_prod_cb3` | `ExecutionMode=1`, `MaximumConsecutiveLosingGroups=3` | Accepted `13` groups (`8W/5L`, `61.54%` WR, `+$206.88`, Final Balance `$3206.88`), then **stopped cleanly after 3 consecutive losing groups**, rejecting `1,629` subsequent signals with `"Stopped after 3 consecutive losing groups"`. |
| `p4_4_ema50_margin_reject` | `ExecutionMode=1`, `MinFreeMarginReserveMoney=999999.0` | `[MarginCheck]` blocked entries (`0` accepted trades, `$3000.00` balance untouched, reserve breach logged explicitly in `opportunities.csv`). |
| `p4_4_ema50_daily_loss_halt` | `ExecutionMode=1`, `EnableMaxDailyLoss=true`, `MaxDailyLossMoney=5.0` | Accepted `19` groups (`13W/6L`, `+$305.22`), logged `11` intraday rejections (`"Daily loss limit reached"`), and safely resumed on subsequent trading days after server midnight reset. |

---

## 4. Untested / Live-Chart Validation Remaining
- Interactive demo-chart terminal kill / manual position closure mid-trade (real broker process restart recovery `ReconcileStartup` against live MT5 Demo positions) should be observed briefly on a live Demo chart once `PHASE 4.5` & `4.6` EAs are also ready for multi-EA chart testing.
- Real-money execution (`AllowRealAccountExecution=true`) remains **NOT PERMITTED** during Phase 4 build & demo validation.
