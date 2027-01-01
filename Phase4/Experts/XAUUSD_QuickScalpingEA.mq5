//+------------------------------------------------------------------+
//|                                     XAUUSD_QuickScalpingEA.mq5   |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.5   |
//|   INDEPENDENT Quick Scalping EA (3-8 batch basket, M5+M1)        |
//|   Uses shared Phase 4 Execution/Risk/Recovery core               |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property version   "4.00"
#property description "Phase 4 Quick Scalping EA [ON HOLD / UNDER DEVELOPMENT - PAPER RESEARCH ONLY]: Failed OOS/session edge benchmarks (PF < 0.90). Keep ExecutionMode=PAPER_TRADING; do not deploy live."
#property strict

#include "..\Include\Execution\ExecutionTypes.mqh"
#include "..\Include\Execution\IExecutionEngine.mqh"
#include "..\Include\Execution\PaperExecutionEngine.mqh"
#include "..\Include\Execution\BrokerExecutionEngine.mqh"
#include "..\Include\Risk\AccountSafetyGuard.mqh"
#include "..\Include\Risk\StopLevelValidator.mqh"
#include "..\Include\Risk\MarginManager.mqh"
#include "..\Include\Risk\RiskManager.mqh"
#include "..\Include\Risk\PortfolioRiskManager.mqh"
#include "..\Include\Trading\OrderMetadata.mqh"
#include "..\Include\Trading\TradeGroupManager.mqh"
#include "..\Include\Trading\TradeTransactionManager.mqh"
#include "..\Include\Trading\PositionRecoveryManager.mqh"
#include "..\Include\Persistence\PersistenceManager.mqh"
#include "..\Include\Reporting\PerformanceTracker.mqh"
#include "..\Include\Reporting\CSVLogger.mqh"
#include "..\Include\Reporting\Dashboard.mqh"

#include "..\Include\Strategies\QuickScalping\QuickScalpingSignal.mqh"
#include "..\Include\Strategies\QuickScalping\BasketManager.mqh"

enum ENUM_SCALP_EXECUTION_STYLE
  {
   SCALP_STYLE_SIMULTANEOUS_BASKET = 0, // Simultaneous 3-8 legs + whole-basket TP/SL
   SCALP_STYLE_STAGGERED_LIFO      = 1, // Staggered seconds layering + reverse-order (LIFO 5..1) exit
   SCALP_STYLE_INDIVIDUAL_RR       = 2  // Strictly individual trades (no group): own SL & exact R:R TP
  };

//+------------------------------------------------------------------+
//| EA Inputs                                                        |
//+------------------------------------------------------------------+
input group "=== Phase 4 Execution Mode & Broker Safety ==="
input ENUM_EXECUTION_MODE ExecutionMode              = EXEC_PAPER_TRADING;       // Default ALWAYS Paper Trading (0=Paper, 1=Broker)
input bool                AllowRealAccountExecution  = false;                    // Safety lock: MUST be true for REAL account orders
input long                MagicNumber                = P4_MAGIC_SCALPING_DEFAULT;// Independent MagicNumber namespace (420000)
input ulong               BrokerDeviationPoints      = 30;                       // Max slippage deviation (points)
input int                 MaxOrderRetryAttempts      = 2;                        // Bounded retries on non-executed requotes
input double              MinFreeMarginReserveMoney  = 50.0;                     // Min free margin reserve ($)
input double              MinFreeMarginReservePct    = 10.0;                     // Min free margin reserve (% of equity)

input group "=== Master Switches & Emergency Controls ==="
input string              ExperimentID               = "QSCALP-M1M5-V1";         // Log/report identifier
input bool                EnableTrading              = true;                     // Master ON/OFF (OFF pauses new batches, keeps managing open)
input bool                EmergencyCloseAllPositions = false;                    // Separate manual switch: close ALL positions owned by THIS EA

input group "=== Quick Scalping Signal (Bias + Entry Momentum) ==="
input ENUM_TIMEFRAMES     BiasTimeframe              = PERIOD_M5;                // Higher-timeframe bias (PERIOD_M5 for M1, PERIOD_M15/H1 for M5)
input ENUM_TIMEFRAMES     EntryTimeframe             = PERIOD_M1;                // Entry & ATR timeframe (PERIOD_M1 or PERIOD_M5)
input int                 M5FastEMAPeriod            = 9;                        // Bias fast EMA period
input int                 M5SlowEMAPeriod            = 21;                       // Bias slow EMA period
input int                 M1EMAPeriod                = 9;                        // Entry pullback EMA period
input int                 M1ATRPeriod                = 14;                       // Entry ATR period
input double              MinM1BodyRatio             = 0.40;                     // Min M1 impulse Body/Range ratio
input double              M1PullbackTouchATRMult     = 0.30;                     // Max M1 pullback distance to M1 EMA in ATR
input double              MinM1ATRPrice              = 0.40;                     // Min M1 ATR ($) to avoid dead low-volatility chop
input double              MaxAllowedSpreadPoints     = 35.0;                     // Max allowed spread (points) relative to scalp target

input group "=== Batch Controls (3 to 8 Positions) ==="
input ENUM_SCALP_EXECUTION_STYLE ScalpStyle          = SCALP_STYLE_SIMULTANEOUS_BASKET; // Simultaneous basket vs Staggered LIFO vs Individual 1:R
input int                 MinTradesPerBatch          = 3;                        // Allowed minimum positions per batch/sequence (3..8; 1 in Individual mode)
input int                 MaxTradesPerBatch          = 8;                        // Allowed maximum positions per batch/sequence (Min..8)
input int                 TradesPerBatch             = 3;                        // Positions per batch (Basket/LIFO); Individual mode always opens 1 per signal
input int                 MaxActiveBaskets           = 1;                        // Maximum concurrent baskets OR concurrent individual trades
input double              IndividualRiskRewardRatio  = 3.0;                      // Individual mode TP/SL multiple (e.g. 3.0 -> $1.50 SL gives $4.50 TP)
input bool                AllowSimultaneousOpposite  = false;                    // False = single direction only at any time

input group "=== Staggered Layering & Reverse LIFO Exit (Style 1) ==="
input int                 StaggerSecondsBetweenTrades = 20;                      // Seconds wait before adding next leg (2..8)
input double              MinStepPointsBetweenLayers = 0.0;                      // Min price move (points) since previous leg (0 = time-only)
input double              LIFOTriggerPoints          = 40.0;                     // Last-leg favorable points (>= Bid/Ask) to start LIFO 5->1 unwind
input double              MinLIFOTriggerNetMoney     = 0.15;                     // Min net floating profit ($) on last leg to trigger LIFO
input double              MinUnwindLegNetMoney       = 0.05;                     // Min net floating profit ($) per leg closed during reverse unwind
input bool                StrictContiguousLIFO       = true;                     // true = stop reverse unwind at first non-profitable leg

input group "=== Fixed Basket Risk Budget & Management ==="
input bool                UseFixedLotPerTrade        = false;                    // false = divide TotalBasketRiskBudget across N trades; true = fixed lot below
input double              FixedLotPerTrade           = 0.01;                     // Lot per trade ONLY when UseFixedLotPerTrade=true
input double              TotalBasketRiskBudgetMoney = 30.0;                     // Fixed total SL risk budget across ALL trades in batch ($)
input double              BasketNetProfitTargetMoney = 6.0;                      // Net basket profit target ($) above all costs
input double              MaxBasketLossMoney         = 35.0;                     // Hard max floating net loss per basket ($)
input double              ProtectiveSL_ATRMult       = 2.50;                     // Per-position protective SL = Max(MinSL, Mult * M1_ATR)
input double              MinProtectiveSLPrice       = 1.50;                     // Minimum per-position protective SL distance ($)
input double              CatastrophicSafetyTPMult   = 4.00;                     // Optional wide per-position broker TP safety cap (0 = none, basket closes dynamically)
input int                 MaxBasketHoldMinutes       = 15;                       // Maximum holding time per basket before timeout exit

input group "=== Cooldown, Daily & Portfolio Protection ==="
input int                 CooldownMinutesAfterBasket = 3;                        // Cooldown minutes after basket completion
input int                 MaxBatchesPerDay           = 12;                       // Maximum batches/sequences per day (0 = Unlimited while ON)
input bool                EnableSharedCrossEARiskCap = false;                    // Monitor combined EMA50 + Scalp + VWAP risk
input double              MaxSharedAccountOpenRiskMoney = 200.0;                 // Max combined managed-EA open SL risk ($)
input bool                EnableMaxDailyLoss         = true;                     // Daily loss halt
input double              MaxDailyLossMoney          = 100.0;                    // Max daily loss ($)
input bool                EnableMaxAccountDrawdown   = false;                    // Max floating DD halt
input double              MaxAccountDrawdownMoney    = 300.0;                    // Max DD ($)
input int                 MaximumConsecutiveLosses   = 4;                        // Consecutive losing baskets before stop
input bool                ResetConsecutiveLossStop   = false;                    // Manual reset switch

input group "=== Simulation Costs (Paper Mode) ==="
input double              CommissionPerLotRoundTrip  = 7.0;                      // Simulated $7/lot round-trip commission (Paper mode)
input double              SlippagePointsPerSide      = 0.0;                      // Simulated slippage (points, Paper mode)
input bool                SimulateOvernightSwap      = true;                     // Accrue overnight swap in Paper mode

input group "=== Session Filter (Broker Server HH:MM) ==="
input bool                EnableSessionFilter        = false;                    // Restrict new entries to configured session windows
input bool                EnableLondonSession        = true;                     // Enable Window 1 (London Open: ~13:30-17:30 IST = 10:00-14:00 EET)
input int                 LondonStartHour            = 10;                       // Window 1 start hour (0..23, Server time)
input int                 LondonStartMinute          = 0;                        // Window 1 start minute (0..59)
input int                 LondonEndHour              = 14;                       // Window 1 end hour exclusive (0..23, Server time)
input int                 LondonEndMinute            = 0;                        // Window 1 end minute (0..59)
input bool                EnableOverlapSession       = true;                     // Enable Window 2 (London/NY Overlap: ~18:30-22:30 IST = 15:00-19:00 EET)
input int                 OverlapStartHour           = 15;                       // Window 2 start hour (0..23, Server time)
input int                 OverlapStartMinute         = 0;                        // Window 2 start minute (0..59)
input int                 OverlapEndHour             = 19;                       // Window 2 end hour exclusive (0..23, Server time)
input int                 OverlapEndMinute           = 0;                        // Window 2 end minute (0..59)

//+------------------------------------------------------------------+
//| Modules & State                                                  |
//+------------------------------------------------------------------+
CQuickScalpingSignal     g_signal;
CBasketManager           g_basketMgr;
CRiskManager             g_riskMgr;
CPortfolioRiskManager    g_portfolioRisk;
CPaperExecutionEngine    g_paperEngine;
CBrokerExecutionEngine   g_brokerEngine;
IExecutionEngine        *g_exec = NULL;
CTradeGroupManager       g_groups;
CTradeTransactionManager g_txMgr;
CPositionRecoveryManager g_recovery;
CPerformanceTracker      g_perf;
CCSVLogger               g_csv;
CPersistenceManager      g_persist;
CDashboard               g_dashboard;

bool                     g_isTester       = false;
bool                     g_isVisualTester = false;
bool                     g_safetyBlocked  = false;
string                   g_safetyBlockMsg = "";
datetime                 g_lastBasketCloseTime = 0;
int                      g_todayDayKey    = 0;
int                      g_todayBatches   = 0;
double                   g_lastM1ATR      = 0.0;
double                   g_lastM1EMA      = 0.0;

//+------------------------------------------------------------------+
int CalcDayKey(const datetime tm)
  {
   MqlDateTime m;
   TimeToStruct(tm, m);
   return m.year * 10000 + m.mon * 100 + m.day;
  }

//+------------------------------------------------------------------+
void SavePersistentState(void)
  {
   if(!g_isTester && g_exec != NULL)
      g_persist.SaveState(*g_exec, g_groups, g_perf, g_portfolioRisk, MagicNumber, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
void GetStatusPresentation(string &outText, color &outColor)
  {
   if(EmergencyCloseAllPositions)
     {
      outText  = "EMERGENCY CLOSE TRIGGERED";
      outColor = clrOrangeRed;
      return;
     }
   if(g_safetyBlocked)
     {
      outText  = "BLOCKED (Safety Lock)";
      outColor = clrOrangeRed;
      return;
     }
   if(ExecutionMode == EXEC_BROKER_ORDERS && !g_recovery.IsReconciled())
     {
      outText  = "BLOCKED (Unreconciled)";
      outColor = clrOrangeRed;
      return;
     }
   if(g_groups.IsStoppedByLossLimit())
     {
      outText  = "STOPPED (Loss Limit Reached)";
      outColor = clrTomato;
      return;
     }
   if(!EnableTrading)
     {
      outText  = "OFF (New Batches Paused)";
      outColor = clrGold;
      return;
     }
   outText  = (ExecutionMode == EXEC_BROKER_ORDERS) ? "ON (Broker Scalping)" : "ON (Paper Scalping)";
   outColor = clrLimeGreen;
  }

//+------------------------------------------------------------------+
void RefreshDashboard(void)
  {
   if(g_isTester && !g_isVisualTester)
      return;

   string statusText = ""; color statusClr = clrWhite;
   GetStatusPresentation(statusText, statusClr);

   SPerformanceStats stats;
   g_perf.GetStats(stats);

   string metricVal = (g_lastM1ATR > 0.0)
                      ? ("ATR=" + DoubleToString(g_lastM1ATR, 2) + " | Today=" + IntegerToString(g_todayBatches) + "/" + IntegerToString(MaxBatchesPerDay))
                      : "Warming up...";

   int openPos    = (g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0;
   double floatPL = (g_exec != NULL) ? g_exec.GetTotalFloatingPL() : 0.0;

   g_dashboard.Update(statusText, statusClr, "M1 ATR/Batches:", metricVal, stats,
                      openPos, g_groups.GetPendingGroupCount(),
                      g_groups.GetConsecutiveLosingGroups(),
                      g_groups.GetMaxConsecutiveLosingGroups(), floatPL);
  }

//+------------------------------------------------------------------+
void OnManagedTradeClosed(const SManagedTrade &closedTrade)
  {
   g_perf.RecordTradeClosed(closedTrade);
   g_csv.LogClosedTrade(closedTrade);
   g_csv.LogEvent("TRADE_CLOSED", closedTrade.groupId,
                  "TradeID=" + IntegerToString(closedTrade.tradeId) +
                  " PosID=" + IntegerToString((long)closedTrade.brokerPositionId) +
                  " Reason=" + closedTrade.closeReason +
                  " NetPL=" + DoubleToString(closedTrade.netPL, 2));

   SOpportunityGroup finGrp;
   bool didFin = false, trigStop = false;
   g_groups.OnTradeClosed(closedTrade, finGrp, didFin, trigStop);

   if(didFin)
     {
      g_lastBasketCloseTime = (closedTrade.closeTime > 0) ? closedTrade.closeTime : TimeCurrent();
      g_perf.RecordGroupFinalized(finGrp);
      g_csv.LogOpportunity(finGrp);
      g_csv.LogEvent("BASKET_CLOSED", finGrp.opportunityId,
                     "Result=" + GroupResultToString(finGrp.resultClass) +
                     " NetPL=" + DoubleToString(finGrp.actualGroupNetPL, 2) +
                     " ConsecLosses=" + IntegerToString(finGrp.consecutiveLossCountAfter));

      if(trigStop)
        {
         string msg = "QuickScalp stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                      " consecutive losing baskets. Manual reset required.";
         Print("[XAUUSD_QuickScalpingEA] ", msg);
         g_csv.LogEvent("LOSS_LIMIT_STOP", finGrp.opportunityId, msg);
        }
     }
  }

//+------------------------------------------------------------------+
void LogRejectedBatch(const long oppId, const SQuickScalpSignal &sig, const double sl,
                      const double plannedRisk, const string reason)
  {
   g_perf.RecordOpportunityRejected(reason);

   SOpportunityGroup rej;
   ResetOpportunityGroup(rej);
   rej.opportunityId            = oppId;
   rej.magicNumber              = MagicNumber;
   rej.executionMode            = ExecutionMode;
   rej.direction                = sig.direction;
   rej.signalCandleTime         = sig.signalM1BarTime;
   rej.emaValue                 = sig.m1EMA;
   rej.previousEMA              = sig.m5FastEMA;
   rej.previousClose            = sig.m1PrevClose;
   rej.latestClose              = sig.m1LatestClose;
   rej.crossoverHigh            = sig.m1LatestHigh;
   rej.crossoverLow             = sig.m1LatestLow;
   rej.bodyToRangeRatio         = sig.m1BodyRatio;
   rej.atr14                    = sig.m1ATR;
   rej.stopLoss                 = sl;
   rej.plannedGroupRisk         = plannedRisk;
   rej.resultClass              = GROUP_REJECTED;
   rej.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   rej.rejectionReason          = reason;

   g_csv.LogOpportunity(rej);
   g_csv.LogEvent("BATCH_REJECTED", oppId, SignalDirectionToString(sig.direction) + " | " + reason);
   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalM1BarTime,
                                sig.m1LatestLow, sig.m1LatestHigh, sl, 0.0, false, reason);
   SavePersistentState();
  }

//+------------------------------------------------------------------+
int CountOpenLegsForGroup(const long groupId)
  {
   if(g_exec == NULL) return 0;
   int cnt = 0;
   int tot = g_exec.GetOpenTradeCount();
   for(int i = 0; i < tot; i++)
     {
      SManagedTrade tr;
      if(g_exec.GetOpenTrade(i, tr) && tr.isOpen && tr.groupId == groupId)
         cnt++;
     }
   return cnt;
  }

//+------------------------------------------------------------------+
bool GetLatestLegInfoForGroup(const long groupId, datetime &outOpenTime, double &outEntryPrice, double &outLotSize)
  {
   outOpenTime   = 0;
   outEntryPrice = 0.0;
   outLotSize    = 0.0;
   if(g_exec == NULL) return false;

   bool found = false;
   int tot = g_exec.GetOpenTradeCount();
   for(int i = 0; i < tot; i++)
     {
      SManagedTrade tr;
      if(g_exec.GetOpenTrade(i, tr) && tr.isOpen && tr.groupId == groupId)
        {
         outOpenTime   = tr.openTime;
         outEntryPrice = tr.entryPrice;
         outLotSize    = tr.lotSize;
         found         = true;
        }
     }
   return found;
  }

//+------------------------------------------------------------------+
bool IsMinuteOfDayInRange(const int mod, const int startHour, const int startMin, const int endHour, const int endMin)
  {
   int s = startHour * 60 + startMin;
   int e = endHour * 60 + endMin;
   if(s == e) return true;
   return (s < e) ? (mod >= s && mod < e) : (mod >= s || mod < e);
  }

//+------------------------------------------------------------------+
bool IsWithinAllowedSessions(const datetime tm)
  {
   if(!EnableSessionFilter) return true;
   MqlDateTime sdt;
   TimeToStruct(tm, sdt);
   int mod = sdt.hour * 60 + sdt.min;
   if(EnableLondonSession && IsMinuteOfDayInRange(mod, LondonStartHour, LondonStartMinute, LondonEndHour, LondonEndMinute))
      return true;
   if(EnableOverlapSession && IsMinuteOfDayInRange(mod, OverlapStartHour, OverlapStartMinute, OverlapEndHour, OverlapEndMinute))
      return true;
   return false;
  }

//+------------------------------------------------------------------+
void TryAddStaggeredLayer(const MqlTick &tick)
  {
   if(ScalpStyle != SCALP_STYLE_STAGGERED_LIFO || g_exec == NULL) return;
   if(!EnableTrading || EmergencyCloseAllPositions || g_safetyBlocked || g_groups.IsStoppedByLossLimit()) return;
   if(!IsWithinAllowedSessions(tick.time)) return;
   if(ExecutionMode == EXEC_BROKER_ORDERS && !g_recovery.IsReconciled()) return;

   int pending = g_groups.GetPendingGroupCount();
   if(pending <= 0) return;

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(pt <= 0.0) return;
   double curSpreadPts = (tick.ask - tick.bid) / pt;
   if(MaxAllowedSpreadPoints > 0.0 && curSpreadPts > MaxAllowedSpreadPoints) return;
   if(g_lastM1ATR > 0.0 && g_lastM1ATR < MinM1ATRPrice) return;

   for(int i = 0; i < pending; i++)
     {
      SOpportunityGroup grp;
      if(!g_groups.GetPendingGroup(i, grp)) continue;
      if(grp.expectedTradeCount >= P4_MAX_GROUP_TRADES) continue;

      int openLegs = CountOpenLegsForGroup(grp.opportunityId);
      if(openLegs <= 0 || openLegs >= TradesPerBatch) continue;

      datetime lastOpenTm = 0; double lastEntryPx = 0.0; double legLot = 0.0;
      if(!GetLatestLegInfoForGroup(grp.opportunityId, lastOpenTm, lastEntryPx, legLot)) continue;

      if(StaggerSecondsBetweenTrades > 0 && (tick.time - lastOpenTm) < StaggerSecondsBetweenTrades)
         continue;

      double rawQuote   = (grp.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
      double entryPrice = (ExecutionMode == EXEC_PAPER_TRADING)
                          ? g_riskMgr.ApplyEntrySlippage(grp.direction, rawQuote)
                          : P4NormalizePriceToTick(_Symbol, rawQuote);

      if(MinStepPointsBetweenLayers > 0.0)
        {
         double stepPts = MathAbs(entryPrice - lastEntryPx) / pt;
         if(stepPts + 1e-6 < MinStepPointsBetweenLayers)
            continue;
        }

      double atrUse = (g_lastM1ATR > 0.0) ? g_lastM1ATR : grp.atr14;
      if(atrUse <= 0.0) atrUse = MinM1ATRPrice;
      double slDist = P4NormalizePriceToTick(_Symbol, MathMax(MinProtectiveSLPrice, atrUse * ProtectiveSL_ATRMult));
      double sl     = (grp.direction == SIGNAL_BUY)
                      ? P4NormalizePriceToTick(_Symbol, entryPrice - slDist)
                      : P4NormalizePriceToTick(_Symbol, entryPrice + slDist);
      if(sl <= 0.0) continue;

      double singleRisk = 0.0;
      if(!g_riskMgr.CalculatePlannedTradeRisk(grp.direction, legLot, entryPrice, sl, singleRisk))
         continue;

      double currentOpenSLRisk = g_exec.GetTotalOpenSLRiskMoney(g_riskMgr);
      if(currentOpenSLRisk + singleRisk > MaxBasketLossMoney + 1e-8)
         continue;

      string lotErr = ""; double checkedLot = 0.0;
      if(!g_riskMgr.ValidateAndNormalizeLot(legLot, 1, (ExecutionMode == EXEC_BROKER_ORDERS), checkedLot, lotErr))
         continue;

      double lots[1], entries[1], tps[1];
      string cmts[1];
      lots[0]    = checkedLot;
      entries[0] = P4NormalizePriceToTick(_Symbol, entryPrice);
      tps[0]     = 0.0;
      if(CatastrophicSafetyTPMult > 0.0)
        {
         tps[0] = (grp.direction == SIGNAL_BUY)
                  ? P4NormalizePriceToTick(_Symbol, entryPrice + CatastrophicSafetyTPMult * slDist)
                  : P4NormalizePriceToTick(_Symbol, entryPrice - CatastrophicSafetyTPMult * slDist);
        }
      cmts[0] = BuildGroupOrderComment("L", grp.opportunityId, grp.expectedTradeCount);

      SExecutionGroupResult res; long ids[]; string err = "";
      if(g_exec.OpenGroup(grp.opportunityId, grp.direction, 1, lots, entries, sl, tps,
                          tick.time, curSpreadPts, cmts, res, ids, err) && res.fills[0].success)
        {
         g_groups.AppendTradeToPendingGroup(grp.opportunityId, res.fills[0].tradeId,
                                            res.fills[0].positionId, res.fills[0].orderTicket,
                                            res.fills[0].fillPrice, res.fills[0].takeProfit,
                                            res.fills[0].filledLot, singleRisk);
         g_csv.LogEvent("LAYER_ADDED", grp.opportunityId,
                        SignalDirectionToString(grp.direction) + " Leg=" +
                        IntegerToString(grp.expectedTradeCount + 1) +
                        " Price=" + DoubleToString(res.fills[0].fillPrice, _Digits) +
                        " SL=" + DoubleToString(sl, _Digits));
         SavePersistentState();
        }
     }
  }

//+------------------------------------------------------------------+
void MonitorOpenBaskets(const MqlTick &tick)
  {
   if(g_exec == NULL) return;

   //--- 1. Engine SL/TP & floating sync
   SManagedTrade closedTrades[];
   g_exec.ProcessTick(tick, g_riskMgr, closedTrades);

   int closedCount = ArraySize(closedTrades);
   for(int i = 0; i < closedCount; i++)
      OnManagedTradeClosed(closedTrades[i]);

   //--- 2. Emergency close all positions owned by this EA
   if(EmergencyCloseAllPositions && g_exec.GetOpenTradeCount() > 0)
     {
      SManagedTrade emClosed[];
      string emErr = "";
      g_exec.CloseAllOpenTrades("EMERGENCY", g_riskMgr, emClosed, emErr);
      for(int i = 0; i < ArraySize(emClosed); i++)
         OnManagedTradeClosed(emClosed[i]);
      if(emErr != "")
         g_csv.LogEvent("EMERGENCY_CLOSE_WARN", 0, emErr);
      SavePersistentState();
      g_perf.UpdateEquityDrawdown(g_exec.GetTotalFloatingPL());
      return;
     }

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   //--- 3. Individual R:R trades exit purely on their own SL/TP; Basket/LIFO modes monitor group targets
   if(ScalpStyle != SCALP_STYLE_INDIVIDUAL_RR)
     {
      int pending = g_groups.GetPendingGroupCount();
      for(int i = pending - 1; i >= 0; i--)
        {
         SOpportunityGroup grp;
         if(!g_groups.GetPendingGroup(i, grp)) continue;

         if(ScalpStyle == SCALP_STYLE_STAGGERED_LIFO && pt > 0.0)
           {
            int lifoIdx[];
            int toClose = g_basketMgr.CollectLIFOCloseIndices(grp.opportunityId, tick, pt,
                                                             LIFOTriggerPoints, MinLIFOTriggerNetMoney,
                                                             MinUnwindLegNetMoney, StrictContiguousLIFO,
                                                             *g_exec, lifoIdx);
            for(int c = 0; c < toClose; c++)
              {
               int idx = lifoIdx[c];
               if(idx < 0 || idx >= g_exec.GetOpenTradeCount())
                  continue;
               SManagedTrade legClosed; string lErr = "";
               if(g_exec.CloseTradeByIndex(idx, "LIFO_TP", g_riskMgr, legClosed, lErr))
                 {
                  OnManagedTradeClosed(legClosed);
                  closedCount++;
                 }
               else if(lErr != "")
                  g_csv.LogEvent("LIFO_CLOSE_WARN", grp.opportunityId, lErr);
              }

            if(!g_groups.FindPendingGroupById(grp.opportunityId, grp))
               continue;
           }

         SBasketMonitorAction act;
         if(g_basketMgr.EvaluateOpenBasket(grp.opportunityId, grp.entryTime, tick.time, *g_exec, act) && act.shouldClose)
           {
            SManagedTrade bClosed[];
            string bErr = "";
            g_exec.CloseGroup(grp.opportunityId, act.closeReason, g_riskMgr, bClosed, bErr);
            for(int k = 0; k < ArraySize(bClosed); k++)
               OnManagedTradeClosed(bClosed[k]);

            if(bErr != "")
               g_csv.LogEvent("BASKET_CLOSE_WARN", grp.opportunityId, bErr);
            closedCount += ArraySize(bClosed);
           }
        }
     }

   if(closedCount > 0)
      SavePersistentState();

   if(closedCount > 0 || g_exec.GetOpenTradeCount() > 0)
      g_perf.UpdateEquityDrawdown(g_exec.GetTotalFloatingPL());
  }

//+------------------------------------------------------------------+
void HandleQuickScalpSignal(const SQuickScalpSignal &sig, const MqlTick &tick)
  {
   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalM1BarTime);

   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult safety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, safety))
        {
         g_safetyBlocked  = true;
         g_safetyBlockMsg = safety.rejectReason;
         LogRejectedBatch(oppId, sig, 0.0, 0.0, "[SafetyLock] " + safety.rejectReason);
         return;
        }
      g_safetyBlocked  = false;
      g_safetyBlockMsg = "";

      if(!g_recovery.IsReconciled())
        {
         LogRejectedBatch(oppId, sig, 0.0, 0.0, "Blocked: broker positions not yet reconciled");
         return;
        }
     }

   if(!EnableTrading || EmergencyCloseAllPositions)
     {
      LogRejectedBatch(oppId, sig, 0.0, 0.0, "Entries disabled or emergency close active");
      return;
     }

   if(g_groups.IsStoppedByLossLimit())
     {
      LogRejectedBatch(oppId, sig, 0.0, 0.0,
                       "Stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) + " losing baskets");
      return;
     }

   if(!IsWithinAllowedSessions(tick.time))
     {
      MqlDateTime sdt;
      TimeToStruct(tick.time, sdt);
      LogRejectedBatch(oppId, sig, 0.0, 0.0,
                       StringFormat("Outside allowed session windows (Server=%02d:%02d)", sdt.hour, sdt.min));
      return;
     }

   if(MaxBatchesPerDay > 0 && g_todayBatches >= MaxBatchesPerDay)
     {
      LogRejectedBatch(oppId, sig, 0.0, 0.0, "Daily max batches limit (" + IntegerToString(MaxBatchesPerDay) + ") reached");
      return;
     }

   if(g_lastBasketCloseTime > 0 && CooldownMinutesAfterBasket > 0)
     {
      int sinceClose = (int)(tick.time - g_lastBasketCloseTime);
      if(sinceClose < CooldownMinutesAfterBasket * 60)
        {
         LogRejectedBatch(oppId, sig, 0.0, 0.0,
                          "Cooldown active (" + IntegerToString(sinceClose) + "s / " +
                          IntegerToString(CooldownMinutesAfterBasket * 60) + "s)");
         return;
        }
     }

   if(sig.m1ATR < MinM1ATRPrice)
     {
      LogRejectedBatch(oppId, sig, 0.0, 0.0,
                       "Low M1 ATR (" + DoubleToString(sig.m1ATR, 2) + " < " + DoubleToString(MinM1ATRPrice, 2) + ")");
      return;
     }

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double curSpreadPts = (pt > 0.0) ? ((tick.ask - tick.bid) / pt) : 0.0;
   if(MaxAllowedSpreadPoints > 0.0 && curSpreadPts > MaxAllowedSpreadPoints)
     {
      LogRejectedBatch(oppId, sig, 0.0, 0.0,
                       "Spread (" + DoubleToString(curSpreadPts, 1) + " pts) > max (" + DoubleToString(MaxAllowedSpreadPoints, 1) + ")");
      return;
     }

   //--- Concurrency & opposite-direction guard
   if(!AllowSimultaneousOpposite)
     {
      ENUM_SIGNAL_DIRECTION oppDir = (sig.direction == SIGNAL_BUY) ? SIGNAL_SELL : SIGNAL_BUY;
      if(g_groups.CountPendingByDirection(oppDir) > 0)
        {
         LogRejectedBatch(oppId, sig, 0.0, 0.0, "Opposite direction basket active");
         return;
        }
     }

   double rawQuote   = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double entryPrice = (ExecutionMode == EXEC_PAPER_TRADING)
                       ? g_riskMgr.ApplyEntrySlippage(sig.direction, rawQuote)
                       : P4NormalizePriceToTick(_Symbol, rawQuote);

   double spreadPrice = tick.ask - tick.bid;
   int reqTradeCount = (ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR) ? 1 : TradesPerBatch;
   SBasketPlan plan;
   if(!g_basketMgr.BuildBasketPlan(sig.direction, reqTradeCount, entryPrice, sig.m1ATR,
                                   ProtectiveSL_ATRMult, MinProtectiveSLPrice,
                                   (ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR) ? true : UseFixedLotPerTrade,
                                   FixedLotPerTrade,
                                   TotalBasketRiskBudgetMoney, spreadPrice,
                                   g_riskMgr, (ExecutionMode == EXEC_BROKER_ORDERS), plan))
     {
      LogRejectedBatch(oppId, sig, plan.protectiveSL, plan.plannedBasketRiskMoney, plan.rejectReason);
      return;
     }

   SPerformanceStats st;
   g_perf.GetStats(st);
   SPortfolioCheckResult portRes;
   if(!g_portfolioRisk.EvaluatePortfolioEntry(sig.direction, plan.plannedBasketRiskMoney,
                                              g_groups, *g_exec, g_riskMgr, _Symbol, MagicNumber,
                                              st.totalRealizedNetPL, g_exec.GetTotalFloatingPL(),
                                              st.maxDrawdownMoney, portRes))
     {
      LogRejectedBatch(oppId, sig, plan.protectiveSL, plan.plannedBasketRiskMoney, portRes.rejectReason);
      return;
     }

   int plannedMaxLegs = plan.tradeCount;
   int initialOpenLegs = (ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR || ScalpStyle == SCALP_STYLE_STAGGERED_LIFO) ? 1 : plannedMaxLegs;

   double lots[], entries[], tps[];
   string cmts[];
   ArrayResize(lots, initialOpenLegs); ArrayResize(entries, initialOpenLegs);
   ArrayResize(tps, initialOpenLegs);  ArrayResize(cmts, initialOpenLegs);

   double safetyTP = 0.0;
   if(ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR)
     {
      double slDist = MathAbs(entryPrice - plan.protectiveSL);
      safetyTP = (sig.direction == SIGNAL_BUY)
                 ? P4NormalizePriceToTick(_Symbol, entryPrice + IndividualRiskRewardRatio * slDist)
                 : P4NormalizePriceToTick(_Symbol, entryPrice - IndividualRiskRewardRatio * slDist);
     }
   else if(CatastrophicSafetyTPMult > 0.0)
     {
      double slDist = MathAbs(entryPrice - plan.protectiveSL);
      safetyTP = (sig.direction == SIGNAL_BUY)
                 ? P4NormalizePriceToTick(_Symbol, entryPrice + CatastrophicSafetyTPMult * slDist)
                 : P4NormalizePriceToTick(_Symbol, entryPrice - CatastrophicSafetyTPMult * slDist);
     }

   string cmtPrefix = (ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR) ? "I" : ((ScalpStyle == SCALP_STYLE_STAGGERED_LIFO) ? "L" : "B");
   for(int i = 0; i < initialOpenLegs; i++)
     {
      lots[i]    = plan.lotPerTrade;
      entries[i] = P4NormalizePriceToTick(_Symbol, entryPrice);
      tps[i]     = safetyTP;
      cmts[i]    = BuildGroupOrderComment(cmtPrefix, oppId, i);
     }

   datetime entryTime = (tick.time > 0) ? tick.time : TimeCurrent();
   SExecutionGroupResult execRes;
   long createdIds[];
   string execErr = "";
   bool ok = g_exec.OpenGroup(oppId, sig.direction, initialOpenLegs, lots, entries, plan.protectiveSL,
                              tps, entryTime, curSpreadPts, cmts, execRes, createdIds, execErr);

   if(!ok && execRes.filledCount == 0)
     {
      if(execRes.uncertainState) g_recovery.MarkUnreconciled();
      LogRejectedBatch(oppId, sig, plan.protectiveSL, plan.plannedBasketRiskMoney, execErr);
      return;
     }

   int actualCount = execRes.filledCount > 0 ? execRes.filledCount : initialOpenLegs;

   SOpportunityGroup grp;
   ResetOpportunityGroup(grp);
   grp.opportunityId             = oppId;
   grp.magicNumber               = MagicNumber;
   grp.executionMode             = ExecutionMode;
   grp.direction                 = sig.direction;
   grp.signalCandleTime          = sig.signalM1BarTime;
   grp.entryTime                 = entryTime;
   grp.emaValue                  = sig.m1EMA;
   grp.previousEMA               = sig.m5FastEMA;
   grp.previousClose             = sig.m1PrevClose;
   grp.latestClose               = sig.m1LatestClose;
   grp.crossoverHigh             = sig.m1LatestHigh;
   grp.crossoverLow              = sig.m1LatestLow;
   grp.bodyToRangeRatio          = sig.m1BodyRatio;
   grp.atr14                     = sig.m1ATR;
   grp.stopLoss                  = plan.protectiveSL;
   grp.expectedTradeCount        = actualCount;
   grp.partialFillDetected       = execRes.partialExecution || !ok;
   grp.plannedGroupRisk          = plan.plannedBasketRiskMoney;
   grp.portfolioOpenRiskAtEntry  = portRes.projectedOpenRiskMoney;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   grp.rejectionReason           = (!ok) ? ("PARTIAL_BATCH: " + execErr) : "";

   int slot = 0;
   for(int i = 0; i < initialOpenLegs && slot < P4_MAX_GROUP_TRADES; i++)
     {
      if(execRes.fills[i].success)
        {
         grp.tradeIds[slot]           = execRes.fills[i].tradeId;
         grp.brokerPositionIds[slot]  = execRes.fills[i].positionId;
         grp.brokerOrderTickets[slot] = execRes.fills[i].orderTicket;
         grp.entryPrices[slot]        = execRes.fills[i].fillPrice;
         grp.takeProfits[slot]        = execRes.fills[i].takeProfit;
         grp.lotSizes[slot]           = execRes.fills[i].filledLot;
         slot++;
        }
     }

   if(ScalpStyle == SCALP_STYLE_STAGGERED_LIFO)
      grp.plannedGroupRisk = (plan.plannedBasketRiskMoney / (double)MathMax(1, plannedMaxLegs)) * (double)actualCount;

   g_todayBatches++;
   g_groups.RegisterActiveGroup(grp);
   g_perf.RecordOpportunityAccepted();
   g_csv.LogEvent(grp.partialFillDetected ? "PARTIAL_BATCH_OPENED" : "BASKET_OPENED", oppId,
                  SignalDirectionToString(sig.direction) + " Legs=" + IntegerToString(actualCount) +
                  "/" + IntegerToString(plannedMaxLegs) + " LotEach=" + DoubleToString(plan.lotPerTrade, 2) +
                  " RiskBudget=$" + DoubleToString(grp.plannedGroupRisk, 2) +
                  " Target=$" + DoubleToString(BasketNetProfitTargetMoney, 2));

   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalM1BarTime,
                                sig.m1LatestLow, sig.m1LatestHigh, plan.protectiveSL, safetyTP, true, "");
   SavePersistentState();
  }

//+------------------------------------------------------------------+
int OnInit(void)
  {
   g_isTester       = (bool)MQLInfoInteger(MQL_TESTER);
   g_isVisualTester = (bool)MQLInfoInteger(MQL_VISUAL_MODE);
   g_safetyBlocked  = false;
   g_safetyBlockMsg = "";
   g_todayDayKey    = 0;
   g_todayBatches   = 0;
   g_lastBasketCloseTime = 0;

   bool singleAllowed = (ScalpStyle == SCALP_STYLE_INDIVIDUAL_RR);
   if(MagicNumber <= 0 || (!singleAllowed && (MinTradesPerBatch < 3 || TradesPerBatch < MinTradesPerBatch)) ||
      MaxTradesPerBatch > 8 || TradesPerBatch > MaxTradesPerBatch ||
      MaxActiveBaskets < 1 || TotalBasketRiskBudgetMoney <= 0.0 ||
      BasketNetProfitTargetMoney <= 0.0 || MaxBasketLossMoney <= 0.0 ||
      (singleAllowed && IndividualRiskRewardRatio <= 0.0) ||
      LondonStartHour < 0 || LondonStartHour > 23 || LondonEndHour < 0 || LondonEndHour > 23 ||
      LondonStartMinute < 0 || LondonStartMinute > 59 || LondonEndMinute < 0 || LondonEndMinute > 59 ||
      OverlapStartHour < 0 || OverlapStartHour > 23 || OverlapEndHour < 0 || OverlapEndHour > 23 ||
      OverlapStartMinute < 0 || OverlapStartMinute > 59 || OverlapEndMinute < 0 || OverlapEndMinute > 59)
     {
      Print("[XAUUSD_QuickScalpingEA] Invalid batch, session, or risk budget input parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_signal.Init(_Symbol, M5FastEMAPeriod, M5SlowEMAPeriod, M1EMAPeriod, M1ATRPeriod,
                     MinM1BodyRatio, M1PullbackTouchATRMult, 0, BiasTimeframe, EntryTimeframe))
      return INIT_FAILED;

   g_basketMgr.Init(_Symbol, singleAllowed ? 1 : MinTradesPerBatch, MaxTradesPerBatch,
                    BasketNetProfitTargetMoney, MaxBasketLossMoney, MaxBasketHoldMinutes, singleAllowed);

   double effComm = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : CommissionPerLotRoundTrip;
   double effSlip = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : SlippagePointsPerSide;
   bool   effSwap = (ExecutionMode == EXEC_BROKER_ORDERS) ? false : SimulateOvernightSwap;

   g_riskMgr.Init(_Symbol, false, MaxBasketLossMoney, MaximumConsecutiveLosses, effComm, effSlip, effSwap);

   ENUM_CONCURRENCY_MODE cMode = AllowSimultaneousOpposite ? CONCURRENCY_PORTFOLIO_CAP : CONCURRENCY_DIR_RESTRICTED;
   g_portfolioRisk.Init(cMode, MaxActiveBaskets, MaxActiveBaskets, 0,
                        false, 0.0, false, 0.0,
                        EnableMaxDailyLoss, MaxDailyLossMoney,
                        EnableMaxAccountDrawdown, MaxAccountDrawdownMoney,
                        EnableSharedCrossEARiskCap, MaxSharedAccountOpenRiskMoney);

   g_paperEngine.Init(_Symbol, MagicNumber, CommissionPerLotRoundTrip, 1);
   g_brokerEngine.Init(_Symbol, MagicNumber, AllowRealAccountExecution,
                       BrokerDeviationPoints, MaxOrderRetryAttempts, 100,
                       MinFreeMarginReserveMoney, MinFreeMarginReservePct, 1);

   g_exec = (ExecutionMode == EXEC_BROKER_ORDERS) ? (IExecutionEngine*)GetPointer(g_brokerEngine)
                                                  : (IExecutionEngine*)GetPointer(g_paperEngine);

   g_groups.Init(MaximumConsecutiveLosses, 1, 0, false);
   g_perf.Reset();
   g_txMgr.Init(_Symbol, MagicNumber);
   g_recovery.Init(_Symbol, MagicNumber);

   g_csv.Init("QUICK_SCALP", _Symbol, EntryTimeframe, MagicNumber, ExperimentID, g_isTester);
   g_persist.Init(g_csv.GetFolder());

   long acctTradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult initSafety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, initSafety))
        {
         g_safetyBlocked  = true;
         g_safetyBlockMsg = initSafety.rejectReason;
         g_csv.LogEvent("SAFETY_BLOCK_INIT", 0, g_safetyBlockMsg);
        }
     }

   if(!g_isTester)
     {
      datetime restoredBar = 0;
      if(g_persist.LoadState(*g_exec, g_groups, g_perf, g_portfolioRisk, restoredBar))
         g_signal.SetLastEvaluatedBarTime(restoredBar);

      if(ResetConsecutiveLossStop && UninitializeReason() != REASON_CHARTCHANGE &&
         (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
        {
         g_groups.ManualResetStopState();
         g_csv.LogEvent("MANUAL_RESET", 0, "Manual reset of consecutive loss stop");
        }
     }

   SManagedTrade offClosed[]; SOpportunityGroup offFin[]; bool recStop = false; SRecoverySummary recSum;
   g_recovery.ReconcileStartup(*g_exec, g_groups, offClosed, offFin, recStop, recSum);
   for(int i = 0; i < ArraySize(offClosed); i++) { g_perf.RecordTradeClosed(offClosed[i]); g_csv.LogClosedTrade(offClosed[i]); }
   for(int i = 0; i < ArraySize(offFin); i++) { g_perf.RecordGroupFinalized(offFin[i]); g_csv.LogOpportunity(offFin[i]); }

   SavePersistentState();

   g_dashboard.Init(ChartID(), _Symbol, EntryTimeframe,
                    "XAUUSD QUICK SCALP [DEV HOLD]", ExperimentID,
                    ExecutionMode, acctTradeMode, MagicNumber,
                    (!g_isTester || g_isVisualTester));
   g_csv.LogEvent("INIT", 0, "QuickScalp EA initialized | Mode=" + ExecutionModeToString(ExecutionMode) +
                  " Batch=" + IntegerToString(TradesPerBatch) + " Budget=$" + DoubleToString(TotalBasketRiskBudgetMoney, 2));
   RefreshDashboard();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   SavePersistentState();
   g_csv.FlushAll();
   g_csv.CloseAll();
   g_dashboard.DestroyPanel();
   if(reason == REASON_REMOVE || reason == REASON_PROGRAM)
      g_dashboard.DestroyAllMarkers();
   g_signal.Deinit();
  }

//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(ExecutionMode != EXEC_BROKER_ORDERS || g_exec == NULL) return;
   SManagedTrade closedTrade; bool didClose = false;
   if(g_txMgr.ProcessTransaction(trans, request, result, *g_exec, closedTrade, didClose) && didClose)
     {
      OnManagedTradeClosed(closedTrade);
      g_perf.UpdateEquityDrawdown(g_exec.GetTotalFloatingPL());
      SavePersistentState();
      RefreshDashboard();
     }
  }

//+------------------------------------------------------------------+
void OnTick(void)
  {
   if(g_exec == NULL) return;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 || tick.ask <= 0.0 || tick.ask < tick.bid || tick.time <= 0)
      return;

   int dk = CalcDayKey(tick.time);
   if(g_todayDayKey == 0 || dk != g_todayDayKey)
     {
      g_todayDayKey  = dk;
      g_todayBatches = 0;
     }

   SPerformanceStats st;
   g_perf.GetStats(st);
   g_portfolioRisk.OnNewTickOrDay(tick.time, st.totalRealizedNetPL);

   MonitorOpenBaskets(tick);
   TryAddStaggeredLayer(tick);

   SQuickScalpSignal sig;
   bool hasSig = g_signal.Evaluate(sig);
   if(sig.validData && sig.isNewBar)
     {
      g_lastM1ATR = sig.m1ATR;
      g_lastM1EMA = sig.m1EMA;
      if(hasSig)
         HandleQuickScalpSignal(sig, tick);
      else
         SavePersistentState();
     }

   RefreshDashboard();
  }

//+------------------------------------------------------------------+
double OnTester(void)
  {
   g_csv.FlushAll();
   SPerformanceStats st;
   g_perf.GetStats(st);

   int closedBaskets = st.winningOpportunities + st.losingOpportunities + st.breakevenOpportunities;
   double wr = (closedBaskets > 0) ? ((double)st.winningOpportunities / (double)closedBaskets * 100.0) : 0.0;
   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();

   Print("========== XAUUSD QUICK SCALPING PHASE 4 [" + ExperimentID + " | " + ExecutionModeToString(ExecutionMode) + "] ==========");
   Print("Baskets Total/Acc/Rej:       ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Baskets Win/Loss/BE/Pending: ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount(), " | WinRate=", DoubleToString(wr, 2), "%");
   Print("Trades Closed/Open:          ", st.closedSimulatedPositions, "/", ((g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0));
   Print("Total Net P/L (Trades/Grps): ", DoubleToString(st.totalRealizedNetPL, 2), " / ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2),
         " | Diff=", DoubleToString(diff, 4));
   Print("Max Floating DD (Money):     ", DoubleToString(st.maxDrawdownMoney, 2));
   Print("============================================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
