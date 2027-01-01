//+------------------------------------------------------------------+
//|                                       XAUUSD_EMA50_Phase2EA.mq5 |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   Research & Experimentation EA (Strict Single-Group Paper Mode) |
//|   STRICT RULE: NO real broker order submission is performed      |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property version   "2.00"
#property description "Phase 2 Research EA: Strict single-active-opportunity paper trading with modular trend, volatility, pullback, and scaled-exit experiment switches."

#include "..\Include\EMAIndicator.mqh"
#include "..\Include\CrossoverSignal.mqh"
#include "..\Include\DynamicStopLoss.mqh"
#include "..\Include\RiskManager.mqh"
#include "..\Include\TrendFilter.mqh"
#include "..\Include\VolatilityFilter.mqh"
#include "..\Include\PullbackEntry.mqh"
#include "..\Include\PositionScaler.mqh"
#include "..\Include\PaperTradingEngine.mqh"
#include "..\Include\TradeGroupManager.mqh"
#include "..\Include\PerformanceTracker.mqh"
#include "..\Include\PersistenceManager.mqh"
#include "..\Include\Dashboard.mqh"

//+------------------------------------------------------------------+
//| Top-level Strategy Preset selector                               |
//+------------------------------------------------------------------+
enum ENUM_STRATEGY_PRESET
  {
   PRESET_FIXED_DOLLAR_1_3        = 0, // Fixed ($1.00 SL / $3.00 TP, scales with lot size)
   PRESET_DYNAMIC_BEST_EXPECTANCY = 1, // Dynamic Best Expectancy (5% Candle SL + Body>=0.50 + PB 25%)
   PRESET_CUSTOM_MANUAL           = 2  // Custom (use all manual inputs below)
  };

//+------------------------------------------------------------------+
//| EA Input Parameters                                              |
//+------------------------------------------------------------------+
input group "=== Mode & Strategy Preset ==="
input ENUM_STRATEGY_PRESET StrategyPreset            = PRESET_FIXED_DOLLAR_1_3; // Select strategy mode (Fixed vs Dynamic Best Expectancy)
input bool            EnablePaperTrading             = true;        // Enable internal paper-trading engine
input bool            EnableTrading                  = true;        // Allow new simulated opportunities

input group "=== Strategy & Signal Settings ==="
input ENUM_TIMEFRAMES Timeframe                      = PERIOD_M5;   // Evaluation timeframe
input int             EMAPeriod                      = 50;          // Built-in EMA period

input group "=== Position & Target Settings ==="
input double          LotSizePerTrade                = 0.01;        // Fixed lot size per simulated trade
input int             TradesPerOpportunity           = 3;           // Simulated trades per crossover group
input ENUM_SL_MODE    StopLossMode                   = SL_FIXED_PRICE_DISTANCE; // SL calculation rule
input double          FixedSLPriceDistance           = 1.00;        // Fixed SL price move from entry ($1.00 => 0.01 lot=$1/$3, 1.00 lot=$100/$300)
input double          RiskRewardRatio                = 3.0;         // Uniform R:R multiple when scaled exits are OFF
input double          DynamicBufferPercent           = 5.0;         // SL buffer (% of crossover candle H-L range, used in Dynamic mode)

input group "=== Risk & Loss-Streak Protection ==="
input int             MaxConcurrentGroups            = 3;           // Max simultaneous open opportunity groups (1=single, 3=up to 3 multitrades)
input bool            EnableMaximumGroupRisk         = false;       // Reject opportunity if planned group loss exceeds cap
input double          MaximumGroupRiskMoney          = 50.0;        // Max planned loss per group (account currency)
input int             MaximumConsecutiveLosingGroups = 3;           // Stop new entries after N consecutive losing groups
input bool            ResetConsecutiveLossStop       = false;       // Manual restart flag: set true to clear stop

input group "=== Simulation Cost ==="
input double          CommissionPerLotRoundTrip      = 0.0;         // Round-trip commission per 1.00 lot (0.0 = ignore commission)

input group "=== Phase 2 Exp 1 & 2: Candle Size & Volatility Filters ==="
input bool            EnableCandleRangeFilter        = false;       // Exp 1: Enable crossover candle range bounds
input double          MinCrossoverRangePrice         = 0.0;         // Exp 1: Min crossover candle range in price (0=off)
input double          MaxCrossoverRangePrice         = 0.0;         // Exp 1: Max crossover candle range in price (0=off)
input int             ATRPeriod                      = 14;          // ATR period for diagnostics and Exp 2
input bool            EnableATRFilter                = false;       // Exp 2a: Enable fixed ATR bounds
input double          MinATRPrice                    = 0.0;         // Exp 2a: Min ATR(14) in price (0=off)
input double          MaxATRPrice                    = 0.0;         // Exp 2a: Max ATR(14) in price (0=off)
input bool            EnableRelativeATRFilter        = false;       // Exp 2d: Enable scale-invariant ATR/SMA(ATR) filter
input int             ATRBaselineBars                = 100;         // Exp 2d: Baseline bars for ATR moving average
input double          MinRelativeATRRatio            = 0.90;        // Exp 2d: Min ATR / SMA(ATR) ratio (0=off)
input double          MaxRelativeATRRatio            = 0.0;         // Exp 2d: Max ATR / SMA(ATR) ratio (0=off)
input bool            EnableBodyRatioFilter          = false;       // Exp 2b: Require minimum Body/Range ratio
input double          MinBodyToRangeRatio            = 0.40;        // Exp 2b: Min |Close-Open| / (High-Low)
input bool            EnableMaxEMADistFilter         = false;       // Exp 2c: Reject chasing entries far from EMA50
input double          MaxEMADistATRMultiple          = 1.50;        // Exp 2c: Max |Entry-EMA50| in ATR multiples

input group "=== Phase 2 Exp 3-5: Trend & HTF Alignment Filters ==="
input bool            EnableEMASlopeFilter           = false;       // Exp 3: Multi-bar M5 EMA50 slope alignment
input int             EMASlopeLookbackBars           = 10;          // Exp 3: Lookback bars for M5 EMA slope
input double          MinAlignedSlopePrice           = 0.0;         // Exp 3: Min aligned EMA change (0 = strictly >0)
input bool            EnableM15EMAFilter             = false;       // Exp 4: Require M15 Close vs M15 EMA50 alignment
input bool            EnableH1EMAFilter              = false;       // Exp 5: Require H1 Close vs H1 EMA50 alignment

input group "=== Phase 2 Exp 7: Pullback Confirmation Entry ==="
input ENUM_PULLBACK_MODE PullbackMode                = PB_DISABLED; // Exp 7: Entry confirmation mode
input double          PullbackRetracePct             = 30.0;        // Exp 7: Retrace % of risk distance (mode=1)
input int             PullbackExpiryBars             = 3;           // Exp 7: Max M5 bars to wait for pullback/break

input group "=== Phase 2 Exp 8: 3-Trade Scaled Exits ==="
input bool            EnableScaledExits              = false;       // Exp 8: Use per-trade R:R targets
input double          Trade1_RR                      = 1.0;         // Exp 8: Trade 1 R:R target
input double          Trade2_RR                      = 2.0;         // Exp 8: Trade 2 R:R target
input double          Trade3_RR                      = 3.0;         // Exp 8: Trade 3 R:R target
input bool            MoveToBreakevenAfterTrade1     = false;       // Exp 8: Move T2/T3 SL to entry after T1 hits TP

input group "=== Phase 2 Exp 9: Trading Session Time Filter ==="
input bool            EnableSessionFilter            = false;       // Restrict new entries to broker server hours below
input int             SessionStartHour               = 10;          // Session start hour (0-23, broker server time; 10=London open UTC+2)
input int             SessionEndHour                 = 21;          // Session end hour inclusive (0-23, broker server time; 21=NY afternoon)

//+------------------------------------------------------------------+
//| Global Module Instances                                          |
//+------------------------------------------------------------------+
CEMAIndicator       g_ema;
CCrossoverSignal    g_signal;
CRiskManager        g_riskMgr;
CTrendFilter        g_trendFilter;
CVolatilityFilter   g_volFilter;
CPullbackEntry      g_pullback;
CPositionScaler     g_scaler;
CPaperTradingEngine g_paperEngine;
CTradeGroupManager  g_groups;
CPerformanceTracker g_perf;
CPersistenceManager g_persist;
CDashboard          g_dashboard;

double              g_lastDisplayedEMA = 0.0;
bool                g_isTester         = false;

//--- Effective runtime configuration resolved from StrategyPreset
ENUM_SL_MODE        g_effSLMode               = SL_FIXED_PRICE_DISTANCE;
double              g_effFixedSLDist          = 1.00;
double              g_effRiskRewardRatio      = 3.0;
double              g_effDynamicBufferPct     = 5.0;
int                 g_effMaxConcurrentGroups  = 3;
bool                g_effEnableRange          = false;
bool                g_effEnableATR            = false;
bool                g_effEnableRelATR         = false;
bool                g_effEnableBodyRatio      = false;
double              g_effMinBodyRatio         = 0.50;
bool                g_effEnableMaxEMADist     = false;
bool                g_effEnableSlope          = false;
bool                g_effEnableM15            = false;
bool                g_effEnableH1             = false;
ENUM_PULLBACK_MODE  g_effPullbackMode         = PB_DISABLED;
double              g_effPullbackRetracePct   = 25.0;
int                 g_effPullbackExpiryBars   = 3;
bool                g_effEnableScaledExits    = false;
bool                g_effMoveBEAfterTP1       = false;
bool                g_effEnableSession        = false;

//+------------------------------------------------------------------+
//| Resolve effective runtime parameters from StrategyPreset         |
//+------------------------------------------------------------------+
void ResolveEffectiveConfig(void)
  {
   if(StrategyPreset == PRESET_FIXED_DOLLAR_1_3)
     {
      g_effSLMode              = SL_FIXED_PRICE_DISTANCE;
      g_effFixedSLDist         = FixedSLPriceDistance;
      g_effRiskRewardRatio     = RiskRewardRatio;
      g_effDynamicBufferPct    = DynamicBufferPercent;
      g_effMaxConcurrentGroups = MaxConcurrentGroups;
      g_effEnableRange         = false;
      g_effEnableATR           = false;
      g_effEnableRelATR        = false;
      g_effEnableBodyRatio     = false;
      g_effMinBodyRatio        = MinBodyToRangeRatio;
      g_effEnableMaxEMADist    = false;
      g_effEnableSlope         = false;
      g_effEnableM15           = false;
      g_effEnableH1            = false;
      g_effPullbackMode        = PB_DISABLED;
      g_effPullbackRetracePct  = PullbackRetracePct;
      g_effPullbackExpiryBars  = PullbackExpiryBars;
      g_effEnableScaledExits   = false;
      g_effMoveBEAfterTP1      = false;
      g_effEnableSession       = false;
      return;
     }

   if(StrategyPreset == PRESET_DYNAMIC_BEST_EXPECTANCY)
     {
      g_effSLMode              = SL_DYNAMIC_CANDLE_BUFFER;
      g_effFixedSLDist         = FixedSLPriceDistance;
      g_effRiskRewardRatio     = 3.0;
      g_effDynamicBufferPct    = 5.0;
      g_effMaxConcurrentGroups = 1;
      g_effEnableRange         = false;
      g_effEnableATR           = false;
      g_effEnableRelATR        = false;
      g_effEnableBodyRatio     = true;
      g_effMinBodyRatio        = 0.50;
      g_effEnableMaxEMADist    = false;
      g_effEnableSlope         = false;
      g_effEnableM15           = false;
      g_effEnableH1            = false;
      g_effPullbackMode        = PB_RETRACE_PCT_OF_RISK;
      g_effPullbackRetracePct  = 25.0;
      g_effPullbackExpiryBars  = 3;
      g_effEnableScaledExits   = false;
      g_effMoveBEAfterTP1      = false;
      g_effEnableSession       = false;
      return;
     }

   //--- PRESET_CUSTOM_MANUAL: use all individual EA inputs as-is
   g_effSLMode              = StopLossMode;
   g_effFixedSLDist         = FixedSLPriceDistance;
   g_effRiskRewardRatio     = RiskRewardRatio;
   g_effDynamicBufferPct    = DynamicBufferPercent;
   g_effMaxConcurrentGroups = MaxConcurrentGroups;
   g_effEnableRange         = EnableCandleRangeFilter;
   g_effEnableATR           = EnableATRFilter;
   g_effEnableRelATR        = EnableRelativeATRFilter;
   g_effEnableBodyRatio     = EnableBodyRatioFilter;
   g_effMinBodyRatio        = MinBodyToRangeRatio;
   g_effEnableMaxEMADist    = EnableMaxEMADistFilter;
   g_effEnableSlope         = EnableEMASlopeFilter;
   g_effEnableM15           = EnableM15EMAFilter;
   g_effEnableH1            = EnableH1EMAFilter;
   g_effPullbackMode        = PullbackMode;
   g_effPullbackRetracePct  = PullbackRetracePct;
   g_effPullbackExpiryBars  = PullbackExpiryBars;
   g_effEnableScaledExits   = EnableScaledExits;
   g_effMoveBEAfterTP1      = MoveToBreakevenAfterTrade1;
   g_effEnableSession       = EnableSessionFilter;
  }

//+------------------------------------------------------------------+
//| Validate EA inputs                                               |
//+------------------------------------------------------------------+
bool ValidateInputs(string &outError)
  {
   outError = "";
   if(EMAPeriod < 1) { outError = "EMAPeriod must be >= 1"; return false; }
   if(TradesPerOpportunity < 1 || TradesPerOpportunity > MAX_GROUP_TRADES)
     { outError = "TradesPerOpportunity out of range"; return false; }
   if(MaxConcurrentGroups < 1)
     { outError = "MaxConcurrentGroups must be >= 1"; return false; }
   if(!MathIsValidNumber(LotSizePerTrade) || LotSizePerTrade <= 0.0)
     { outError = "LotSizePerTrade must be positive"; return false; }
   if(!MathIsValidNumber(RiskRewardRatio) || RiskRewardRatio <= 0.0)
     { outError = "RiskRewardRatio must be positive"; return false; }
   if(g_effSLMode == SL_FIXED_PRICE_DISTANCE && (!MathIsValidNumber(g_effFixedSLDist) || g_effFixedSLDist <= 0.0))
     { outError = "FixedSLPriceDistance must be positive"; return false; }
   if(g_effSLMode == SL_DYNAMIC_CANDLE_BUFFER && (!MathIsValidNumber(g_effDynamicBufferPct) || g_effDynamicBufferPct <= 0.0))
     { outError = "DynamicBufferPercent must be positive"; return false; }
   if(EnableMaximumGroupRisk && (!MathIsValidNumber(MaximumGroupRiskMoney) || MaximumGroupRiskMoney <= 0.0))
     { outError = "MaximumGroupRiskMoney must be positive when enabled"; return false; }
   if(MaximumConsecutiveLosingGroups < 1)
     { outError = "MaximumConsecutiveLosingGroups must be >= 1"; return false; }
   if(!MathIsValidNumber(CommissionPerLotRoundTrip) || CommissionPerLotRoundTrip < 0.0)
     { outError = "CommissionPerLotRoundTrip cannot be negative"; return false; }
   if(SessionStartHour < 0 || SessionStartHour > 23 || SessionEndHour < 0 || SessionEndHour > 23)
     { outError = "SessionStartHour/SessionEndHour must be between 0 and 23"; return false; }
   return true;
  }

//+------------------------------------------------------------------+
//| Check whether timestamp hour lies within configured session      |
//+------------------------------------------------------------------+
bool IsWithinSessionHours(const datetime t)
  {
   if(!g_effEnableSession)
      return true;
   MqlDateTime dt;
   TimeToStruct(t, dt);
   if(SessionStartHour <= SessionEndHour)
      return (dt.hour >= SessionStartHour && dt.hour <= SessionEndHour);
   return (dt.hour >= SessionStartHour || dt.hour <= SessionEndHour);
  }

//+------------------------------------------------------------------+
//| Status display helper                                            |
//+------------------------------------------------------------------+
void GetStatusPresentation(string &outText, color &outColor)
  {
   if(!EnablePaperTrading)               { outText = "OFF (Paper Engine Disabled)"; outColor = clrSilver; return; }
   if(g_groups.IsStoppedByLossLimit())   { outText = "STOPPED (Loss Limit Reached)"; outColor = clrTomato; return; }
   if(!EnableTrading)                    { outText = "OFF (New Entries Paused)"; outColor = clrGold; return; }
   if(g_pullback.HasPending())           { outText = "ON (Waiting Pullback)"; outColor = clrAqua; return; }
   outText  = "ON (Monitoring)";
   outColor = clrLimeGreen;
  }

//+------------------------------------------------------------------+
//| Refresh on-chart dashboard                                       |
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
                      g_effMaxConcurrentGroups,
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
                                " consecutive losing groups.";
               Print("[XAUUSD_EMA50_Phase2EA] ", stopMsg);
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
//| Reject an opportunity cleanly and record full diagnostic log     |
//+------------------------------------------------------------------+
void RejectOpportunity(const long oppId,
                       const SCrossoverSignal &sig,
                       const STrendDiagnostics &trendDiag,
                       const SVolatilityDiagnostics &volDiag,
                       const double dynamicBuffer,
                       const double stopLoss,
                       const double plannedRisk,
                       const string reason)
  {
   SOpportunityGroup rejGroup;
   g_groups.BuildRejectedGroup(oppId,
                               sig,
                               volDiag.atrValue,
                               volDiag.atrRelativeRatio,
                               trendDiag.emaSlopeN,
                               trendDiag.m15Close,
                               trendDiag.m15EMA50,
                               trendDiag.h1Close,
                               trendDiag.h1EMA50,
                               dynamicBuffer,
                               stopLoss,
                               plannedRisk,
                               reason,
                               rejGroup);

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
//| Compute SL/TP levels according to configured StopLossMode        |
//+------------------------------------------------------------------+
bool ComputeTradeLevels(const SCrossoverSignal &sig,
                        const double entryPrice,
                        const double rrRatio,
                        STradeLevels &outLvls)
  {
   if(g_effSLMode == SL_FIXED_PRICE_DISTANCE)
      return BuildAndValidateFixedPriceLevels(_Symbol, sig.direction, entryPrice, g_effFixedSLDist, rrRatio, outLvls);

   return BuildAndValidateTradeLevels(_Symbol,
                                      sig.direction,
                                      entryPrice,
                                      sig.crossoverHigh,
                                      sig.crossoverLow,
                                      g_effDynamicBufferPct,
                                      rrRatio,
                                      outLvls);
  }

//+------------------------------------------------------------------+
//| Execute validated entry (immediately or when pullback triggers)  |
//+------------------------------------------------------------------+
void ExecuteGroupEntry(const long oppId,
                       const SCrossoverSignal &sig,
                       const STrendDiagnostics &trendDiag,
                       const SVolatilityDiagnostics &volDiag,
                       const MqlTick &tick)
  {
   //--- Enforce configurable max concurrent active groups
   if(g_groups.GetPendingGroupCount() >= g_effMaxConcurrentGroups)
     {
      RejectOpportunity(oppId, sig, trendDiag, volDiag, 0.0, 0.0, 0.0,
                        "Max concurrent groups (" + IntegerToString(g_effMaxConcurrentGroups) + ") already open");
      return;
     }

   double marketEntry  = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double spreadPoints = (_Point > 0.0) ? ((tick.ask - tick.bid) / _Point) : 0.0;

   double entryPrices[];
   double takeProfits[];
   double lotSizes[];
   ArrayResize(entryPrices, TradesPerOpportunity);
   ArrayResize(takeProfits, TradesPerOpportunity);
   ArrayResize(lotSizes, TradesPerOpportunity);

   double sharedDynamicBuffer = 0.0;
   double sharedStopLoss      = 0.0;

   for(int i = 0; i < TradesPerOpportunity; i++)
     {
      double rr = g_scaler.GetRRForTradeIndex(i);
      STradeLevels lvls;
      if(!ComputeTradeLevels(sig, marketEntry, rr, lvls))
        {
         RejectOpportunity(oppId, sig, trendDiag, volDiag, lvls.dynamicBuffer, lvls.stopLoss, 0.0, lvls.rejectReason);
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
      RejectOpportunity(oppId, sig, trendDiag, volDiag, sharedDynamicBuffer, sharedStopLoss,
                        riskCheck.totalGroupRiskMoney, riskCheck.rejectReason);
      return;
     }

   for(int i = 0; i < TradesPerOpportunity; i++)
      lotSizes[i] = riskCheck.normalizedLotPerTrade;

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
      RejectOpportunity(oppId, sig, trendDiag, volDiag, sharedDynamicBuffer, sharedStopLoss,
                        riskCheck.totalGroupRiskMoney, openErr);
      return;
     }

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
   activeGrp.crossoverBody             = sig.crossoverBody;
   activeGrp.bodyToRangeRatio          = sig.bodyToRangeRatio;
   activeGrp.prevCandleDir             = sig.prevCandleDir;
   activeGrp.atr14                     = volDiag.atrValue;
   activeGrp.atrRelRatio               = volDiag.atrRelativeRatio;
   activeGrp.emaSlopeN                 = trendDiag.emaSlopeN;
   activeGrp.m15Close                  = trendDiag.m15Close;
   activeGrp.m15EMA50                  = trendDiag.m15EMA50;
   activeGrp.h1Close                   = trendDiag.h1Close;
   activeGrp.h1EMA50                   = trendDiag.h1EMA50;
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
                      " TP1=" + DoubleToString(takeProfits[0], _Digits) +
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
//| Evaluate new crossover signal with Phase 2 filters               |
//+------------------------------------------------------------------+
void HandleCrossoverSignal(const SCrossoverSignal &sig, const MqlTick &tick)
  {
   g_lastDisplayedEMA = sig.latestEMA;

   if(sig.direction != SIGNAL_BUY && sig.direction != SIGNAL_SELL)
      return;

   if(!EnablePaperTrading || !EnableTrading || g_groups.IsStoppedByLossLimit())
      return;

   //--- Supersede any unfilled pending pullback if a fresh crossover arrives
   if(g_pullback.HasPending())
      g_pullback.Cancel();

   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalCandleTime);

   double plannedEntry = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;

   //--- Always populate trend & volatility diagnostics for CSV audit
   STrendDiagnostics trendDiag;
   bool trendOk = g_trendFilter.Evaluate(g_ema, sig.direction, trendDiag);

   SVolatilityDiagnostics volDiag;
   bool volOk = g_volFilter.Evaluate(sig, plannedEntry, volDiag);

   //--- Enforce configurable concurrent group cap (e.g. up to 3 active opportunity groups)
   if(g_groups.GetPendingGroupCount() >= g_effMaxConcurrentGroups)
     {
      RejectOpportunity(oppId, sig, trendDiag, volDiag, 0.0, 0.0, 0.0,
                        "Max concurrent groups (" + IntegerToString(g_effMaxConcurrentGroups) + ") already open");
      return;
     }

   if(!IsWithinSessionHours(tick.time))
     {
      MqlDateTime dt;
      TimeToStruct(tick.time, dt);
      RejectOpportunity(oppId, sig, trendDiag, volDiag, 0.0, 0.0, 0.0,
                        "Outside session filter (" + IntegerToString(dt.hour) + "h not in " +
                        IntegerToString(SessionStartHour) + "-" + IntegerToString(SessionEndHour) + "h)");
      return;
     }

   if(!trendOk)
     {
      RejectOpportunity(oppId, sig, trendDiag, volDiag, 0.0, 0.0, 0.0, trendDiag.rejectReason);
      return;
     }

   if(!volOk)
     {
      RejectOpportunity(oppId, sig, trendDiag, volDiag, 0.0, 0.0, 0.0, volDiag.rejectReason);
      return;
     }

   //--- Pre-validate levels & risk at signal time before queueing pullback or entering
   STradeLevels baseLvls;
   if(!ComputeTradeLevels(sig, plannedEntry, g_scaler.GetRRForTradeIndex(0), baseLvls))
     {
      RejectOpportunity(oppId, sig, trendDiag, volDiag, baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, baseLvls.rejectReason);
      return;
     }

   if(g_pullback.IsEnabled())
     {
      if(!g_pullback.QueueSignal(oppId, sig, trendDiag, volDiag, plannedEntry, baseLvls.dynamicBuffer, baseLvls.stopLoss))
        {
         RejectOpportunity(oppId, sig, trendDiag, volDiag, baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0,
                           "Failed to queue pullback confirmation");
         return;
        }
      g_persist.LogEvent("PULLBACK_QUEUED", oppId,
                         SignalDirectionToString(sig.direction) +
                         " SignalEntry=" + DoubleToString(plannedEntry, _Digits) +
                         " SL=" + DoubleToString(baseLvls.stopLoss, _Digits));
      return;
     }

   ExecuteGroupEntry(oppId, sig, trendDiag, volDiag, tick);
  }

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_isTester = (bool)MQLInfoInteger(MQL_TESTER);
   ResolveEffectiveConfig();

   string inputErr = "";
   if(!ValidateInputs(inputErr))
     {
      Print("[XAUUSD_EMA50_Phase2EA] Input error: ", inputErr);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_ema.Init(_Symbol, Timeframe, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE))
     {
      Print("[XAUUSD_EMA50_Phase2EA] Failed to initialize M5 EMA50 handle.");
      return INIT_FAILED;
     }

   if(!g_trendFilter.Init(_Symbol, Timeframe, EMAPeriod,
                          g_effEnableSlope, EMASlopeLookbackBars, MinAlignedSlopePrice,
                          g_effEnableM15, g_effEnableH1))
     {
      Print("[XAUUSD_EMA50_Phase2EA] Failed to initialize TrendFilter handles.");
      return INIT_FAILED;
     }

   if(!g_volFilter.Init(_Symbol, Timeframe, ATRPeriod,
                        g_effEnableRange, MinCrossoverRangePrice, MaxCrossoverRangePrice,
                        g_effEnableATR, MinATRPrice, MaxATRPrice,
                        g_effEnableRelATR, ATRBaselineBars, MinRelativeATRRatio, MaxRelativeATRRatio,
                        g_effEnableBodyRatio, g_effMinBodyRatio,
                        g_effEnableMaxEMADist, MaxEMADistATRMultiple))
     {
      Print("[XAUUSD_EMA50_Phase2EA] Failed to initialize VolatilityFilter handle.");
      return INIT_FAILED;
     }

   g_pullback.Init(_Symbol, Timeframe, g_effPullbackMode, g_effPullbackRetracePct, g_effPullbackExpiryBars);
   g_scaler.Init(g_effEnableScaledExits, g_effRiskRewardRatio, Trade1_RR, Trade2_RR, Trade3_RR);
   g_riskMgr.Init(_Symbol, EnableMaximumGroupRisk, MaximumGroupRiskMoney, MaximumConsecutiveLosingGroups, CommissionPerLotRoundTrip);
   g_paperEngine.Init(_Symbol, CommissionPerLotRoundTrip, 1, g_effEnableScaledExits && g_effMoveBEAfterTP1);
   g_groups.Init(MaximumConsecutiveLosingGroups, 1, 0, false);
   g_perf.Reset();
   g_signal.Init(_Symbol, Timeframe, 0);

   g_persist.Init(_Symbol, Timeframe);

   if(!g_isTester)
     {
      datetime restoredBarTime = 0;
      if(g_persist.LoadState(g_paperEngine, g_groups, g_perf, restoredBarTime))
         g_signal.SetLastEvaluatedBarTime(restoredBarTime);

      if(ResetConsecutiveLossStop && UninitializeReason() != REASON_CHARTCHANGE &&
         (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
        {
         g_groups.ManualResetStopState();
         g_persist.LogEvent("MANUAL_RESET", 0, "Manual reset of consecutive loss stop");
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
        }
     }

   g_dashboard.Init(ChartID(), _Symbol, Timeframe);
   g_persist.LogEvent("INIT", 0, "Phase 2 EA initialized");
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

   g_dashboard.DestroyPanel();
   if(reason == REASON_REMOVE || reason == REASON_PROGRAM)
      g_dashboard.DestroyAllMarkers();

   g_volFilter.Deinit();
   g_trendFilter.Deinit();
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

   //--- 1. Always monitor active simulated positions first
   ProcessOpenSimulatedPositions(tick);

   //--- 2. Process pending pullback confirmation if active and concurrent group slot is free
   if(g_pullback.IsEnabled() && g_pullback.HasPending())
     {
      if(g_groups.GetPendingGroupCount() >= g_effMaxConcurrentGroups ||
         !EnablePaperTrading || !EnableTrading || g_groups.IsStoppedByLossLimit())
        {
         g_pullback.Cancel();
        }
      else
        {
         SPendingPullback pb;
         string cancelReason = "";
         int pbStatus = g_pullback.CheckTick(tick, iTime(_Symbol, Timeframe, 0), pb, cancelReason);
         if(pbStatus == 1)
            ExecuteGroupEntry(pb.opportunityId, pb.signal, pb.trendDiag, pb.volDiag, tick);
         else if(pbStatus == -1)
            RejectOpportunity(pb.opportunityId, pb.signal, pb.trendDiag, pb.volDiag,
                              pb.dynamicBuffer, pb.stopLoss, 0.0, cancelReason);
        }
     }

   //--- 3. Evaluate completed-candle EMA 50 crossover once per newly closed bar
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

   RefreshDashboard();
  }

//+------------------------------------------------------------------+
//| Strategy Tester summary & quantitative metrics                   |
//+------------------------------------------------------------------+
double OnTester()
  {
   SPerformanceStats st;
   g_perf.GetStats(st);

   int closedGroups = st.winningOpportunities + st.losingOpportunities + st.breakevenOpportunities;
   double winRate = (closedGroups > 0) ? ((double)st.winningOpportunities / (double)closedGroups * 100.0) : 0.0;
   double expectancy = (closedGroups > 0) ? (st.totalRealizedNetPL / (double)closedGroups) : 0.0;
   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();

   Print("========== XAUUSD EMA50 PHASE 2 EA - TESTER SUMMARY ==========");
   Print("Opportunities Total/Acc/Rej: ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Groups Win/Loss/BE/Pending:  ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount(),
         " | WinRate=", DoubleToString(winRate, 2), "%");
   Print("Simulated Trades Closed/Open:", st.closedSimulatedPositions, "/", g_paperEngine.GetOpenTradeCount());
   Print("Total Gross P/L:             ", DoubleToString(st.totalRealizedGrossPL, 2));
   Print("Total Commission:            ", DoubleToString(st.totalCommission, 2));
   Print("Total Net P/L (Trades):      ", DoubleToString(st.totalRealizedNetPL, 2));
   Print("Total Net P/L (Groups):      ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2));
   Print("Expectancy ($/Group):        ", DoubleToString(expectancy, 2));
   Print("Reconciliation Diff (T-G):   ", DoubleToString(diff, 4));
   Print("Max Drawdown (Money):        ", DoubleToString(st.maxDrawdownMoney, 2));
   Print("Final Consecutive Losses:    ", g_groups.GetConsecutiveLosingGroups(),
         " | Stopped: ", (g_groups.IsStoppedByLossLimit() ? "YES" : "NO"));
   Print("==============================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
