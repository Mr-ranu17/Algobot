//+------------------------------------------------------------------+
//|                                         XAUUSD_EMA50_PaperEA.mq5 |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|   Paper-trading Expert Advisor for XAUUSD M5 EMA 50 crossovers   |
//|   STRICT PHASE 1: NO real broker order submission is performed   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property version   "1.00"
#property description "Phase 1 Paper-Trading EA: MT5 built-in EMA 50 crossover on M5, 3-trade opportunity groups, dynamic candle-range SL buffer, 1:3 R:R TP, and 3-consecutive-loss stop protection."

#include "..\Include\EMAIndicator.mqh"
#include "..\Include\CrossoverSignal.mqh"
#include "..\Include\DynamicStopLoss.mqh"
#include "..\Include\RiskManager.mqh"
#include "..\Include\PaperTradingEngine.mqh"
#include "..\Include\TradeGroupManager.mqh"
#include "..\Include\PerformanceTracker.mqh"
#include "..\Include\PersistenceManager.mqh"
#include "..\Include\Dashboard.mqh"

//+------------------------------------------------------------------+
//| EA Input Parameters                                              |
//+------------------------------------------------------------------+
input group "=== Mode & Master Switches ==="
input bool            EnablePaperTrading             = true;        // Enable internal paper-trading engine
input bool            EnableTrading                  = true;        // Allow new simulated opportunities

input group "=== Strategy & Signal Settings ==="
input ENUM_TIMEFRAMES Timeframe                      = PERIOD_M5;   // Evaluation timeframe
input int             EMAPeriod                      = 50;          // Built-in EMA period

input group "=== Position & Target Settings ==="
input double          LotSizePerTrade                = 0.01;        // Fixed lot size per simulated trade
input int             TradesPerOpportunity           = 3;           // Simulated trades per crossover group
input double          RiskRewardRatio                = 3.0;         // Take Profit R:R multiple (1:3)
input double          DynamicBufferPercent           = 10.0;        // SL buffer (% of crossover candle H-L range) - test in Strategy Tester

input group "=== Risk & Loss-Streak Protection ==="
input bool            AllowOverlappingGroups         = false;       // Allow new group while an earlier group is still open
input bool            EnableMaximumGroupRisk         = false ;       // Reject opportunity if planned group loss exceeds cap
input double          MaximumGroupRiskMoney          = 50.0;        // Max planned loss per group (account currency)
input int             MaximumConsecutiveLosingGroups = 3;           // Stop new entries after N consecutive losing groups
input bool            ResetConsecutiveLossStop       = false;       // Manual restart flag: set true to clear 3-loss stop

input group "=== Simulation Cost & Diagnostics ==="
input double          CommissionPerLotRoundTrip      = 0.0;         // Optional estimated round-trip commission per 1.00 lot

//+------------------------------------------------------------------+
//| Global Module Instances                                          |
//+------------------------------------------------------------------+
CEMAIndicator       g_ema;
CCrossoverSignal    g_signal;
CRiskManager        g_riskMgr;
CPaperTradingEngine g_paperEngine;
CTradeGroupManager  g_groups;
CPerformanceTracker g_perf;
CPersistenceManager g_persist;
CDashboard          g_dashboard;

double              g_lastDisplayedEMA = 0.0;
bool                g_isTester         = false;

//+------------------------------------------------------------------+
//| Validate all EA input parameters                                 |
//+------------------------------------------------------------------+
bool ValidateInputs(string &outError)
  {
   outError = "";

   if(EMAPeriod < 1)
     {
      outError = "EMAPeriod must be >= 1";
      return false;
     }
   if(TradesPerOpportunity < 1 || TradesPerOpportunity > MAX_GROUP_TRADES)
     {
      outError = "TradesPerOpportunity must be between 1 and " + IntegerToString(MAX_GROUP_TRADES);
      return false;
     }
   if(!MathIsValidNumber(LotSizePerTrade) || LotSizePerTrade <= 0.0)
     {
      outError = "LotSizePerTrade must be positive";
      return false;
     }
   if(!MathIsValidNumber(RiskRewardRatio) || RiskRewardRatio <= 0.0)
     {
      outError = "RiskRewardRatio must be positive";
      return false;
     }
   if(!MathIsValidNumber(DynamicBufferPercent) || DynamicBufferPercent <= 0.0)
     {
      outError = "DynamicBufferPercent must be positive";
      return false;
     }
   if(EnableMaximumGroupRisk && (!MathIsValidNumber(MaximumGroupRiskMoney) || MaximumGroupRiskMoney <= 0.0))
     {
      outError = "MaximumGroupRiskMoney must be positive when EnableMaximumGroupRisk is true";
      return false;
     }
   if(MaximumConsecutiveLosingGroups < 1)
     {
      outError = "MaximumConsecutiveLosingGroups must be >= 1";
      return false;
     }
   if(!MathIsValidNumber(CommissionPerLotRoundTrip) || CommissionPerLotRoundTrip < 0.0)
     {
      outError = "CommissionPerLotRoundTrip cannot be negative";
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Determine current EA operational status label & color            |
//+------------------------------------------------------------------+
void GetStatusPresentation(string &outText, color &outColor)
  {
   if(!EnablePaperTrading)
     {
      outText  = "OFF (Paper Engine Disabled)";
      outColor = clrSilver;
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
      outText  = "OFF (New Entries Paused)";
      outColor = clrGold;
      return;
     }

   outText  = "ON (Monitoring)";
   outColor = clrLimeGreen;
  }

//+------------------------------------------------------------------+
//| Refresh the on-chart dashboard                                   |
//+------------------------------------------------------------------+
void RefreshDashboard(void)
  {
   string statusText = "";
   color  statusClr  = clrWhite;
   GetStatusPresentation(statusText, statusClr);

   SPerformanceStats stats;
   g_perf.GetStats(stats);

   g_dashboard.Update(statusText,
                      statusClr,
                      g_lastDisplayedEMA,
                      stats,
                      g_paperEngine.GetOpenTradeCount(),
                      g_groups.GetPendingGroupCount(),
                      g_groups.GetConsecutiveLosingGroups(),
                      g_groups.GetMaxConsecutiveLosingGroups(),
                      g_paperEngine.GetTotalFloatingPL());
  }

//+------------------------------------------------------------------+
//| Monitor open simulated positions on every tick                   |
//+------------------------------------------------------------------+
void ProcessOpenSimulatedPositions(const MqlTick &tick)
  {
   SSimTrade closedTrades[];
   g_paperEngine.ProcessTick(tick, g_riskMgr, closedTrades);

   int closedCount = ArraySize(closedTrades);
   if(closedCount > 0)
     {
      for(int i = 0; i < closedCount; i++)
        {
         g_perf.RecordTradeClosed(closedTrades[i]);
         g_persist.LogClosedTrade(closedTrades[i]);
         g_persist.LogEvent("TRADE_CLOSED",
                            closedTrades[i].groupId,
                            "TradeID=" + IntegerToString(closedTrades[i].tradeId) +
                            " Reason=" + closedTrades[i].closeReason +
                            " ClosePrice=" + DoubleToString(closedTrades[i].closePrice, _Digits) +
                            " NetPL=" + DoubleToString(closedTrades[i].netPL, 2));

         SOpportunityGroup finalizedGroup;
         bool didFinalize   = false;
         bool triggeredStop = false;
         g_groups.OnTradeClosed(closedTrades[i], finalizedGroup, didFinalize, triggeredStop);

         if(didFinalize)
           {
            g_perf.RecordGroupFinalized(finalizedGroup);
            g_persist.LogOpportunity(finalizedGroup);
            g_persist.LogEvent("GROUP_CLOSED",
                               finalizedGroup.opportunityId,
                               "Result=" + GroupResultToString(finalizedGroup.resultClass) +
                               " NetPL=" + DoubleToString(finalizedGroup.actualGroupNetPL, 2) +
                               " ConsecLosses=" + IntegerToString(finalizedGroup.consecutiveLossCountAfter));

            if(triggeredStop)
              {
               string stopMsg = "New entries stopped after " +
                                IntegerToString(finalizedGroup.consecutiveLossCountAfter) +
                                " consecutive losing groups. Manual restart with ResetConsecutiveLossStop=true required.";
               Print("[XAUUSD_EMA50_PaperEA] ", stopMsg);
               g_persist.LogEvent("TRADING_STOPPED", finalizedGroup.opportunityId, stopMsg);
              }
           }
        }

      g_perf.UpdateEquityDrawdown(g_paperEngine.GetTotalFloatingPL());
      if(!g_isTester)
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
     }
   else
     {
      g_perf.UpdateEquityDrawdown(g_paperEngine.GetTotalFloatingPL());
     }
  }

//+------------------------------------------------------------------+
//| Reject an opportunity cleanly and record audit log               |
//+------------------------------------------------------------------+
void RejectOpportunity(const long oppId,
                       const SCrossoverSignal &sig,
                       const double dynamicBuffer,
                       const double stopLoss,
                       const double plannedRisk,
                       const string reason)
  {
   SOpportunityGroup rejGroup;
   g_groups.BuildRejectedGroup(oppId, sig, dynamicBuffer, stopLoss, plannedRisk, reason, rejGroup);

   g_perf.RecordOpportunityRejected(reason);
   g_persist.LogOpportunity(rejGroup);
   g_persist.LogEvent("GROUP_REJECTED", oppId, reason);
   g_dashboard.DrawSignalMarker(oppId,
                                sig.direction,
                                sig.signalCandleTime,
                                sig.crossoverLow,
                                sig.crossoverHigh,
                                stopLoss,
                                0.0,
                                false,
                                reason);

   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
//| Evaluate crossover opportunity and initialize 3 simulated trades |
//+------------------------------------------------------------------+
void HandleCrossoverSignal(const SCrossoverSignal &sig, const MqlTick &tick)
  {
   //--- Keep dashboard EMA current on every new bar
   g_lastDisplayedEMA = sig.latestEMA;

   if(sig.direction != SIGNAL_BUY && sig.direction != SIGNAL_SELL)
      return;

   //--- If user manually disabled paper engine, new entries, or 3-loss limit stopped trading, do not create new opportunities
   if(!EnablePaperTrading || !EnableTrading || g_groups.IsStoppedByLossLimit())
      return;

   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalCandleTime);
   g_persist.LogEvent("SIGNAL_" + SignalDirectionToString(sig.direction),
                      oppId,
                      "BarTime=" + TimeToString(sig.signalCandleTime, TIME_DATE | TIME_MINUTES) +
                      " PrevClose=" + DoubleToString(sig.previousClose, _Digits) +
                      " PrevEMA=" + DoubleToString(sig.previousEMA, _Digits + 2) +
                      " LatestClose=" + DoubleToString(sig.latestClose, _Digits) +
                      " LatestEMA=" + DoubleToString(sig.latestEMA, _Digits + 2));

   //--- 1. Enforce single-active-group rule when overlapping groups are disabled
   if(!AllowOverlappingGroups && g_groups.GetPendingGroupCount() > 0)
     {
      RejectOpportunity(oppId, sig, 0.0, 0.0, 0.0,
                        "Overlapping group blocked while " +
                        IntegerToString(g_groups.GetPendingGroupCount()) + " group(s) remain open");
      return;
     }

   //--- 2. Determine first valid market entry price after crossover confirmation
   double marketEntry = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double spreadPoints = 0.0;
   if(_Point > 0.0)
      spreadPoints = (tick.ask - tick.bid) / _Point;

   double entryPrices[];
   double takeProfits[];
   double lotSizes[];
   ArrayResize(entryPrices, TradesPerOpportunity);
   ArrayResize(takeProfits, TradesPerOpportunity);
   ArrayResize(lotSizes, TradesPerOpportunity);

   double sharedDynamicBuffer = 0.0;
   double sharedStopLoss      = 0.0;

   //--- 3. Compute & validate structural SL, dynamic buffer, and 1:3 TP for each trade
   for(int i = 0; i < TradesPerOpportunity; i++)
     {
      STradeLevels lvls;
      if(!BuildAndValidateTradeLevels(_Symbol,
                                      sig.direction,
                                      marketEntry,
                                      sig.crossoverHigh,
                                      sig.crossoverLow,
                                      DynamicBufferPercent,
                                      RiskRewardRatio,
                                      lvls))
        {
         RejectOpportunity(oppId, sig, lvls.dynamicBuffer, lvls.stopLoss, 0.0, lvls.rejectReason);
         return;
        }

      if(i == 0)
        {
         sharedDynamicBuffer = lvls.dynamicBuffer;
         sharedStopLoss      = lvls.stopLoss;
        }

      entryPrices[i] = NormalizePriceToTick(_Symbol, marketEntry);
      takeProfits[i] = lvls.takeProfit;
     }

   //--- 4. Validate lot size & planned group monetary risk across all trades atomically
   SGroupRiskCheck riskCheck;
   if(!g_riskMgr.EvaluateOpportunityRisk(sig.direction,
                                         LotSizePerTrade,
                                         TradesPerOpportunity,
                                         entryPrices,
                                         sharedStopLoss,
                                         g_groups.GetConsecutiveLosingGroups(),
                                         g_groups.IsStoppedByLossLimit(),
                                         riskCheck))
     {
      RejectOpportunity(oppId, sig, sharedDynamicBuffer, sharedStopLoss,
                        riskCheck.totalGroupRiskMoney, riskCheck.rejectReason);
      return;
     }

   for(int i = 0; i < TradesPerOpportunity; i++)
      lotSizes[i] = riskCheck.normalizedLotPerTrade;

   //--- 5. Open all simulated trades atomically in the internal paper-trading engine
   long   createdTradeIds[];
   string openErr = "";
   if(!g_paperEngine.OpenSimulatedGroup(oppId,
                                          sig.direction,
                                          TradesPerOpportunity,
                                          riskCheck.normalizedLotPerTrade,
                                          entryPrices,
                                          sharedStopLoss,
                                          takeProfits,
                                          tick.time,
                                          spreadPoints,
                                          createdTradeIds,
                                          openErr))
     {
      RejectOpportunity(oppId, sig, sharedDynamicBuffer, sharedStopLoss,
                        riskCheck.totalGroupRiskMoney, openErr);
      return;
     }

   //--- 6. Register active opportunity group
   SOpportunityGroup activeGrp;
   activeGrp.opportunityId             = oppId;
   activeGrp.direction                 = sig.direction;
   activeGrp.signalCandleTime          = sig.signalCandleTime;
   activeGrp.entryTime                 = tick.time;
   activeGrp.emaValue                  = sig.latestEMA;
   activeGrp.previousEMA               = sig.previousEMA;
   activeGrp.previousClose             = sig.previousClose;
   activeGrp.latestClose               = sig.latestClose;
   activeGrp.crossoverHigh             = sig.crossoverHigh;
   activeGrp.crossoverLow              = sig.crossoverLow;
   activeGrp.dynamicBuffer             = sharedDynamicBuffer;
   activeGrp.stopLoss                  = sharedStopLoss;
   activeGrp.expectedTradeCount        = TradesPerOpportunity;
   activeGrp.plannedGroupRisk          = riskCheck.totalGroupRiskMoney;
   activeGrp.actualGroupGrossPL        = 0.0;
   activeGrp.actualGroupNetPL          = 0.0;
   activeGrp.closeTime                 = 0;
   activeGrp.closedTradesCount         = 0;
   activeGrp.resultClass               = GROUP_PENDING;
   activeGrp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   activeGrp.rejectionReason           = "";

   for(int i = 0; i < MAX_GROUP_TRADES; i++)
     {
      if(i < TradesPerOpportunity)
        {
         activeGrp.tradeIds[i]    = createdTradeIds[i];
         activeGrp.entryPrices[i] = entryPrices[i];
         activeGrp.takeProfits[i] = takeProfits[i];
         activeGrp.lotSizes[i]    = lotSizes[i];
        }
      else
        {
         activeGrp.tradeIds[i]    = 0;
         activeGrp.entryPrices[i] = 0.0;
         activeGrp.takeProfits[i] = 0.0;
         activeGrp.lotSizes[i]    = 0.0;
        }
     }

   g_groups.RegisterActiveGroup(activeGrp);
   g_perf.RecordOpportunityAccepted();

   g_persist.LogEvent("GROUP_OPENED",
                      oppId,
                      SignalDirectionToString(sig.direction) +
                      " Trades=" + IntegerToString(TradesPerOpportunity) +
                      " LotEach=" + DoubleToString(riskCheck.normalizedLotPerTrade, 2) +
                      " Entry=" + DoubleToString(entryPrices[0], _Digits) +
                      " SL=" + DoubleToString(sharedStopLoss, _Digits) +
                      " TP=" + DoubleToString(takeProfits[0], _Digits) +
                      " Buffer=" + DoubleToString(sharedDynamicBuffer, _Digits) +
                      " PlannedRisk=" + DoubleToString(riskCheck.totalGroupRiskMoney, 2));

   g_dashboard.DrawSignalMarker(oppId,
                                sig.direction,
                                sig.signalCandleTime,
                                sig.crossoverLow,
                                sig.crossoverHigh,
                                sharedStopLoss,
                                takeProfits[0],
                                true,
                                "Accepted");

   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_isTester = (bool)MQLInfoInteger(MQL_TESTER);

   string inputErr = "";
   if(!ValidateInputs(inputErr))
     {
      Print("[XAUUSD_EMA50_PaperEA] Input error: ", inputErr);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(StringFind(_Symbol, "XAUUSD") < 0 && StringFind(_Symbol, "GOLD") < 0)
     {
      Print("[XAUUSD_EMA50_PaperEA] Warning: Attached symbol is '", _Symbol,
            "'. EA is designed for XAUUSD; using broker contract specs dynamically.");
     }

   if(!g_ema.Init(_Symbol, Timeframe, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE))
     {
      Print("[XAUUSD_EMA50_PaperEA] Failed to initialize MT5 iMA indicator handle.");
      return INIT_FAILED;
     }

   g_riskMgr.Init(_Symbol,
                  EnableMaximumGroupRisk,
                  MaximumGroupRiskMoney,
                  MaximumConsecutiveLosingGroups,
                  CommissionPerLotRoundTrip);

   g_paperEngine.Init(_Symbol, CommissionPerLotRoundTrip, 1);
   g_groups.Init(MaximumConsecutiveLosingGroups, 1, 0, false);
   g_perf.Reset();
   g_signal.Init(_Symbol, Timeframe, 0);

   if(!g_persist.Init(_Symbol, Timeframe))
      Print("[XAUUSD_EMA50_PaperEA] Warning: PersistenceManager failed to initialize CSV headers.");

   //--- Restore persistent state across terminal restarts in live/demo mode
   if(!g_isTester)
     {
      datetime restoredBarTime = 0;
      if(g_persist.LoadState(g_paperEngine, g_groups, g_perf, restoredBarTime))
        {
         g_signal.SetLastEvaluatedBarTime(restoredBarTime);
         Print("[XAUUSD_EMA50_PaperEA] Restored persistent state. OpenTrades=",
               g_paperEngine.GetOpenTradeCount(),
               " ConsecLosses=", g_groups.GetConsecutiveLosingGroups(),
               " Stopped=", (g_groups.IsStoppedByLossLimit() ? "true" : "false"));
        }

      //--- Manual restart reset only when user explicitly enables ResetConsecutiveLossStop
      if(ResetConsecutiveLossStop)
        {
         if(UninitializeReason() != REASON_CHARTCHANGE &&
            (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
           {
            g_groups.ManualResetStopState();
            g_persist.LogEvent("MANUAL_RESET", 0, "User manually reset consecutive loss stop via ResetConsecutiveLossStop=true");
            g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
            Print("[XAUUSD_EMA50_PaperEA] Consecutive loss stop manually reset.");
           }
         Print("[XAUUSD_EMA50_PaperEA] WARNING: ResetConsecutiveLossStop is true. Set it back to false to prevent unintentional reset on future restarts.");
        }
     }

   g_dashboard.Init(ChartID(), _Symbol, Timeframe);
   g_persist.LogEvent("INIT", 0,
                      "Symbol=" + _Symbol +
                      " TF=" + EnumToString(Timeframe) +
                      " EMA=" + IntegerToString(EMAPeriod) +
                      " Lot=" + DoubleToString(LotSizePerTrade, 2) +
                      " Trades=" + IntegerToString(TradesPerOpportunity) +
                      " BufferPct=" + DoubleToString(DynamicBufferPercent, 2) +
                      " Paper=" + (EnablePaperTrading ? "ON" : "OFF") +
                      " Trading=" + (EnableTrading ? "ON" : "OFF"));

   RefreshDashboard();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());

   g_persist.LogEvent("DEINIT", 0, "Deinit reason=" + IntegerToString(reason));
   g_dashboard.DestroyPanel();

   if(reason == REASON_REMOVE || reason == REASON_PROGRAM)
      g_dashboard.DestroyAllMarkers();

   g_ema.Deinit();
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;

   if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid <= 0.0 || tick.ask <= 0.0 || tick.ask < tick.bid || tick.time <= 0)
      return;

   //--- 1. Always monitor existing simulated positions even if new entries are stopped/paused
   ProcessOpenSimulatedPositions(tick);

   //--- 2. Evaluate completed-candle EMA 50 crossover once per newly completed M5 bar
   SCrossoverSignal sig;
   bool hasSignal = g_signal.Evaluate(g_ema, sig);
   if(sig.validData && sig.isNewBar)
     {
      g_lastDisplayedEMA = sig.latestEMA;
      if(hasSignal)
         HandleCrossoverSignal(sig, tick);
      else if(!g_isTester)
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
     }
   else if(g_lastDisplayedEMA <= 0.0)
     {
      double latestEMA = 0.0, prevEMA = 0.0;
      string emaReason = "";
      if(g_ema.GetCompletedPair(latestEMA, prevEMA, emaReason))
         g_lastDisplayedEMA = latestEMA;
     }

   //--- 3. Refresh chart dashboard
   RefreshDashboard();
  }

//+------------------------------------------------------------------+
//| Strategy Tester summary & reconciliation report                  |
//+------------------------------------------------------------------+
double OnTester()
  {
   SPerformanceStats st;
   g_perf.GetStats(st);

   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();

   Print("========== XAUUSD EMA50 PAPER EA - TESTER SUMMARY ==========");
   Print("Opportunities Total/Acc/Rej: ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Groups Win/Loss/BE/Pending:  ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount());
   Print("Simulated Trades Closed/Open:", st.closedSimulatedPositions, "/", g_paperEngine.GetOpenTradeCount());
   Print("Total Gross P/L:             ", DoubleToString(st.totalRealizedGrossPL, 2));
   Print("Total Commission:            ", DoubleToString(st.totalCommission, 2));
   Print("Total Net P/L (Trades):      ", DoubleToString(st.totalRealizedNetPL, 2));
   Print("Total Net P/L (Groups):      ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2));
   Print("Open Floating P/L:           ", DoubleToString(g_paperEngine.GetTotalFloatingPL(), 2));
   Print("Reconciliation Diff (T-G):   ", DoubleToString(diff, 4));
   Print("Max Drawdown (Money):        ", DoubleToString(st.maxDrawdownMoney, 2));
   Print("Final Consecutive Losses:    ", g_groups.GetConsecutiveLosingGroups(),
         " | Stopped: ", (g_groups.IsStoppedByLossLimit() ? "YES" : "NO"));
   Print("============================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
