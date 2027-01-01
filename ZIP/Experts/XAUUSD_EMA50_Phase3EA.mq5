//+------------------------------------------------------------------+
//|                                       XAUUSD_EMA50_Phase3EA.mq5  |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   Research & validation EA (strictly paper-trading, ZERO orders) |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property version   "3.00"
#property description "Phase 3 Research EA: MT5 EMA50 crossover + Body/Range + Pullback confirmation + Portfolio Risk & Cost Simulation. Paper-trading only."

#include "..\Include\ExperimentConfig.mqh"
#include "..\Include\EMAIndicator.mqh"
#include "..\Include\CrossoverSignal.mqh"
#include "..\Include\DynamicStopLoss.mqh"
#include "..\Include\CandleQualityFilter.mqh"
#include "..\Include\VolatilityFilter.mqh"
#include "..\Include\TrendFilter.mqh"
#include "..\Include\PullbackEntry.mqh"
#include "..\Include\RiskManager.mqh"
#include "..\Include\PortfolioRiskManager.mqh"
#include "..\Include\PaperTradingEngine.mqh"
#include "..\Include\TradeGroupManager.mqh"
#include "..\Include\PerformanceTracker.mqh"
#include "..\Include\CSVLogger.mqh"
#include "..\Include\PersistenceManager.mqh"
#include "..\Include\Dashboard.mqh"

//+------------------------------------------------------------------+
//| EA Inputs                                                        |
//+------------------------------------------------------------------+
input group "=== Strategy Preset Selection & Master Switches ==="
input ENUM_P3_EXPERIMENT_PRESET ExperimentPreset     = P3_PRESET_SCALP_A35_B15; // Select Strategy Preset or 0 for Custom Inputs
input string          ExperimentID                   = "A35-B15-075";           // Experiment / Tag identifier in CSV logs
input bool            EnablePaperTrading             = true;            // Master ON/OFF for paper engine
input bool            EnableTrading                  = true;            // Allow new simulated opportunities

input group "=== Strategy, Signal & Position Settings ==="
input ENUM_TIMEFRAMES Timeframe                      = PERIOD_M5;       // Evaluation timeframe
input int             EMAPeriod                      = 50;              // Built-in EMA period
input double          LotSizePerTrade                = 0.01;            // Lot size per simulated trade
input int             TradesPerOpportunity           = 3;               // Trades per opportunity group
input ENUM_SL_MODE    StopLossMode                   = SL_DYNAMIC_CANDLE_BUFFER; // Fixed $ distance or Dynamic candle buffer
input double          FixedSLPriceDistance           = 1.00;            // Fixed SL price distance from entry ($1.00 default)
input double          RiskRewardRatio                = 3.0;             // 1:3 Take Profit multiple
input double          DynamicBufferPercent           = 5.0;             // Structural candle buffer (%)

input group "=== Candle Quality & Volatility Filters ==="
input bool            EnableBodyRatioFilter          = true;            // Body/Range >= threshold
input double          MinBodyToRangeRatio            = 0.50;            // Minimum Body/Range ratio
input bool            EnableNormRangeFilter          = false;           // Normalize range by ATR(14)
input double          MinRangeATRMultiple            = 0.50;            // Min CrossoverRange / ATR
input double          MaxRangeATRMultiple            = 2.50;            // Max CrossoverRange / ATR
input bool            EnableAbsRangeFilter           = false;           // Optional fixed price range filter
input double          MinAbsRangePrice               = 0.0;             // Min range ($)
input double          MaxAbsRangePrice               = 0.0;             // Max range ($)
input int             ATRPeriod                      = 14;              // ATR period
input bool            EnableATRFilter                = false;           // Fixed ATR bounds
input double          MinATRPrice                    = 0.0;             // Min ATR ($)
input double          MaxATRPrice                    = 0.0;             // Max ATR ($)
input bool            EnableRelativeATRFilter        = false;           // ATR / SMA(ATR, baseline)
input int             ATRBaselineBars                = 100;             // Relative ATR SMA window
input double          MinRelativeATRRatio            = 0.0;             // Min relative ATR ratio
input double          MaxRelativeATRRatio            = 0.0;             // Max relative ATR ratio
input bool            EnableATRPercentileFilter      = false;           // Filter LowATR chop by rolling percentile
input int             ATRPercentileWindow            = 500;             // Rolling bars window for ATR rank
input double          MinATRPercentilePct            = 50.0;            // Min ATR percentile rank (0..100)
input double          MaxATRPercentilePct            = 100.0;           // Max ATR percentile rank (0..100)
input bool            EnableMaxEMADistFilter         = false;           // Max entry-to-EMA50 ATR multiple
input double          MaxEMADistATRMultiple          = 1.50;            // Max (Entry-EMA)/ATR
input bool            EnableMaxSLRiskATRFilter       = false;           // Cap extreme SL distance in ATR units
input double          MaxSLRiskATRMultiple           = 2.50;            // Max |Entry-SL|/ATR

input group "=== Trend Alignment Filters ==="
input bool            EnableEMASlopeFilter           = false;           // Multi-bar M5 EMA50 slope
input int             EMASlopeLookbackBars           = 10;              // Bars lookback for slope
input double          MinAlignedSlopePrice           = 0.0;             // Min aligned slope ($)
input bool            EnableM15EMAFilter             = false;           // M15 Bar1 Close vs M15 EMA50
input bool            EnableH1EMAFilter              = false;           // H1 Bar1 Close vs H1 EMA50

input group "=== Pullback Confirmation ==="
input ENUM_PULLBACK_MODE PullbackMode                = PB_RETRACE_PCT_OF_RISK; // Phase 2 pullback mode
input double          PullbackRetracePct             = 25.0;            // Retracement % of |SignalEntry - SL|
input int             PullbackExpiryBars             = 3;               // Expiry window in bars

input group "=== Concurrency, Risk & Circuit Breaker ==="
input ENUM_CONCURRENCY_MODE ConcurrencyMode          = CONCURRENCY_PORTFOLIO_CAP; // Multi-trade sliding cap (CONCURRENCY_PORTFOLIO_CAP) or 0=Single
input int             MaxSimultaneousGroups          = 3;               // Up to N open groups (3=reject 4th while 3 active; allow if 1 closes)
input int             MaxSameDirGroups               = 1;               // Max active groups in same direction
input int             MaxOppositeDirGroups           = 1;               // Max active groups in opposite direction
input bool            EnableMaximumGroupRisk         = false;           // Single-group planned loss cap
input double          MaximumGroupRiskMoney          = 50.0;            // Max planned loss per group ($)
input bool            EnablePortfolioOpenRiskCap     = false;           // Portfolio open SL risk cap
input double          MaxPortfolioOpenRiskMoney      = 100.0;           // Max total open SL risk across portfolio ($)
input bool            EnableMaxCandleRisk            = false;           // Outlier candle planned loss cap
input double          MaxCandleRiskMoney             = 75.0;            // Max structural candle group risk ($)
input bool            EnableMaxDailyLoss             = false;           // Daily realized+floating loss cap
input double          MaxDailyLossMoney              = 150.0;           // Max daily loss ($)
input bool            EnableMaxAccountDrawdown       = false;           // Max floating account DD halt
input double          MaxAccountDrawdownMoney        = 500.0;           // Max account drawdown ($)
input int             MaximumConsecutiveLosingGroups = 3;               // 3 (prod) or 1000 (research expectancy)
input bool            ResetConsecutiveLossStop       = false;           // Manual restart flag

input group "=== Simulation Costs (Paper Mode) ==="
input double          CommissionPerLotRoundTrip      = 7.0;             // $7/lot round-trip baseline
input double          SlippagePointsPerSide          = 0.0;             // Adverse slippage per fill/exit (points)
input bool            SimulateOvernightSwap          = true;            // Accrue broker overnight rollover swap

input group "=== Step 3: Entry Mode (Crossover vs Pure Pullback Bounce) ==="
input ENUM_ENTRY_SIGNAL_MODE EntrySignalMode         = ENTRY_SIGNAL_CROSSOVER; // Crossover vs Pure Pullback Bounce
input int                    PullbackTrendBars       = 5;                      // Prior closed bars on trend side of EMA50
input double                 PullbackTouchATRMult    = 0.0;                    // Max ATR distance to EMA50 touch (0=strict wick touch)
input bool                   PullbackRequireReject   = true;                   // Require bullish/bearish bounce close candle

input group "=== Session & Broker Spread Protection ==="
input bool            EnableSessionFilter            = false;           // Restrict entries to server hour range
input int             SessionStartHour               = 0;               // Start hour inclusive (0..23)
input int             SessionEndHour                 = 7;               // End hour inclusive (0..23)
input bool            EnableMaxSpreadFilter          = false;           // Protect against abnormal spread spikes
input double          MaxAllowedSpreadPoints         = 50.0;            // Max entry spread in points (25 normal, 50 spike cap)

//+------------------------------------------------------------------+
//| Modules & Resolved Configuration                                 |
//+------------------------------------------------------------------+
SExperimentConfig     g_cfg;
CEMAIndicator         g_ema;
CCrossoverSignal      g_signal;
CCandleQualityFilter  g_candleFilter;
CVolatilityFilter     g_volFilter;
CTrendFilter          g_trendFilter;
CPullbackEntry        g_pullback;
CRiskManager          g_riskMgr;
CPortfolioRiskManager g_portfolioRisk;
CPaperTradingEngine   g_paperEngine;
CTradeGroupManager    g_groups;
CPerformanceTracker   g_perf;
CCSVLogger            g_csv;
CPersistenceManager   g_persist;
CDashboard            g_dashboard;

double                g_lastDisplayedEMA = 0.0;
bool                  g_isTester         = false;
bool                  g_isVisualTester   = false;

//+------------------------------------------------------------------+
void ResolveExperimentConfig(void)
  {
   g_cfg.experimentId             = ExperimentID;
   g_cfg.timeframe                = Timeframe;
   g_cfg.emaPeriod                = EMAPeriod;
   g_cfg.lotSizePerTrade          = LotSizePerTrade;
   g_cfg.tradesPerOpportunity     = TradesPerOpportunity;
   g_cfg.slMode                   = StopLossMode;
   g_cfg.fixedSLPriceDist         = FixedSLPriceDistance;
   g_cfg.riskRewardRatio          = RiskRewardRatio;
   g_cfg.dynamicBufferPct         = DynamicBufferPercent;
   g_cfg.enableBodyRatio          = EnableBodyRatioFilter;
   g_cfg.minBodyToRangeRatio      = MinBodyToRangeRatio;
   g_cfg.enableNormRangeFilter    = EnableNormRangeFilter;
   g_cfg.minRangeATRMult          = MinRangeATRMultiple;
   g_cfg.maxRangeATRMult          = MaxRangeATRMultiple;
   g_cfg.enableATRPercentileFilter= EnableATRPercentileFilter;
   g_cfg.atrPercentileWindow      = ATRPercentileWindow;
   g_cfg.minATRPercentilePct      = MinATRPercentilePct;
   g_cfg.maxATRPercentilePct      = MaxATRPercentilePct;
   g_cfg.enableMaxSLRiskATR       = EnableMaxSLRiskATRFilter;
   g_cfg.maxSLRiskATRMult         = MaxSLRiskATRMultiple;
   g_cfg.enableEMASlopeFilter     = EnableEMASlopeFilter;
   g_cfg.emaSlopeLookback         = EMASlopeLookbackBars;
   g_cfg.enableM15Filter          = EnableM15EMAFilter;
   g_cfg.enableH1Filter           = EnableH1EMAFilter;
   g_cfg.entrySignalMode          = (int)EntrySignalMode;
   g_cfg.pbTrendBars              = PullbackTrendBars;
   g_cfg.pbTouchATRMult           = PullbackTouchATRMult;
   g_cfg.pbRequireReject          = PullbackRequireReject;
   g_cfg.pullbackMode             = PullbackMode;
   g_cfg.pullbackRetracePct       = PullbackRetracePct;
   g_cfg.pullbackExpiryBars       = PullbackExpiryBars;
   g_cfg.concurrencyMode          = ConcurrencyMode;
   g_cfg.maxSimultaneousGroups    = MaxSimultaneousGroups;
   g_cfg.maxSameDirGroups         = MaxSameDirGroups;
   g_cfg.maxOppositeDirGroups     = MaxOppositeDirGroups;
   g_cfg.enablePortfolioRiskCap   = EnablePortfolioOpenRiskCap;
   g_cfg.maxPortfolioOpenRiskMoney = MaxPortfolioOpenRiskMoney;
   g_cfg.enableMaxSpreadFilter    = EnableMaxSpreadFilter;
   g_cfg.maxAllowedSpreadPoints   = MaxAllowedSpreadPoints;
   g_cfg.commissionPerLotRT       = CommissionPerLotRoundTrip;
   g_cfg.slippagePointsPerSide    = SlippagePointsPerSide;
   g_cfg.simulateSwap             = SimulateOvernightSwap;

   if(ExperimentPreset >= P3_PRESET_SCALP_A35_B15 && ExperimentPreset <= P3_PRESET_SCALP_R090)
     {
      g_cfg.timeframe                 = PERIOD_M5;
      g_cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      g_cfg.riskRewardRatio           = 0.75;
      g_cfg.dynamicBufferPct          = 5.0;
      g_cfg.enableBodyRatio           = true;
      g_cfg.minBodyToRangeRatio       = 0.50;
      g_cfg.enableNormRangeFilter     = true;
      g_cfg.minRangeATRMult           = 1.00;
      g_cfg.maxRangeATRMult           = 0.0;
      g_cfg.enableATRPercentileFilter = true;
      g_cfg.atrPercentileWindow       = 500;
      g_cfg.minATRPercentilePct       = 35.0;
      g_cfg.maxATRPercentilePct       = 100.0;
      g_cfg.enableEMASlopeFilter      = true;
      g_cfg.emaSlopeLookback          = 10;
      g_cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      g_cfg.pullbackMode              = PB_DISABLED;

      if(ExperimentPreset == P3_PRESET_SCALP_A35_B15)
        {
         g_cfg.experimentId     = "A35-B15-075";
         g_cfg.dynamicBufferPct = 15.0;
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_R125)
        {
         g_cfg.experimentId    = "A35-R125-075";
         g_cfg.minRangeATRMult = 1.25;
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_R125_B15)
        {
         g_cfg.experimentId     = "A35-R125B15-075";
         g_cfg.minRangeATRMult  = 1.25;
         g_cfg.dynamicBufferPct = 15.0;
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_RR090)
        {
         g_cfg.experimentId    = "A35-RR090";
         g_cfg.riskRewardRatio = 0.90;
        }
      else if(ExperimentPreset == P3_PRESET_BALANCED_RR15)
        {
         g_cfg.experimentId    = "A35-RR150";
         g_cfg.riskRewardRatio = 1.50;
        }
      else if(ExperimentPreset == P3_PRESET_R125_RR15)
        {
         g_cfg.experimentId    = "A35-R125-150";
         g_cfg.minRangeATRMult = 1.25;
         g_cfg.riskRewardRatio = 1.50;
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_A35)
        {
         g_cfg.experimentId    = "SCLP-A35";
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_A25)
        {
         g_cfg.experimentId        = "SCLP-A25";
         g_cfg.minATRPercentilePct = 25.0;
        }
      else if(ExperimentPreset == P3_PRESET_SCALP_R100)
        {
         g_cfg.experimentId        = "SCLP-R100";
         g_cfg.minATRPercentilePct = 50.0;
        }
      else // P3_PRESET_SCALP_R090
        {
         g_cfg.experimentId        = "SCLP-R090";
         g_cfg.minRangeATRMult     = 0.90;
         g_cfg.minATRPercentilePct = 50.0;
        }
     }
   else if(ExperimentPreset == P3_PRESET_CLASSIC_RR30)
     {
      g_cfg.experimentId              = "P3-NOPB-BODY";
      g_cfg.timeframe                 = PERIOD_M5;
      g_cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      g_cfg.riskRewardRatio           = 3.0;
      g_cfg.dynamicBufferPct          = 5.0;
      g_cfg.enableBodyRatio           = true;
      g_cfg.minBodyToRangeRatio       = 0.50;
      g_cfg.enableNormRangeFilter     = false;
      g_cfg.enableATRPercentileFilter = false;
      g_cfg.enableEMASlopeFilter      = false;
      g_cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      g_cfg.pullbackMode              = PB_DISABLED;
     }
   else if(ExperimentPreset == P3_PRESET_M15_SWING_PB)
     {
      g_cfg.experimentId              = "P3-E-M15";
      g_cfg.timeframe                 = PERIOD_M15;
      g_cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      g_cfg.riskRewardRatio           = 3.0;
      g_cfg.dynamicBufferPct          = 5.0;
      g_cfg.enableBodyRatio           = true;
      g_cfg.minBodyToRangeRatio       = 0.50;
      g_cfg.enableNormRangeFilter     = false;
      g_cfg.enableATRPercentileFilter = false;
      g_cfg.enableEMASlopeFilter      = false;
      g_cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      g_cfg.pullbackMode              = PB_RETRACE_PCT_OF_RISK;
      g_cfg.pullbackRetracePct        = 25.0;
      g_cfg.pullbackExpiryBars        = 3;
     }
  }

//+------------------------------------------------------------------+
bool ValidateInputs(string &outError)
  {
   outError = "";
   if(g_cfg.emaPeriod < 1) { outError = "EMAPeriod must be >= 1"; return false; }
   if(g_cfg.tradesPerOpportunity < 1 || g_cfg.tradesPerOpportunity > MAX_GROUP_TRADES)
     { outError = "TradesPerOpportunity out of bounds"; return false; }
   if(!MathIsValidNumber(g_cfg.lotSizePerTrade) || g_cfg.lotSizePerTrade <= 0.0)
     { outError = "LotSizePerTrade must be positive"; return false; }
   if(!MathIsValidNumber(g_cfg.riskRewardRatio) || g_cfg.riskRewardRatio <= 0.0)
     { outError = "RiskRewardRatio must be positive"; return false; }
   if(g_cfg.slMode == SL_FIXED_PRICE_DISTANCE && (!MathIsValidNumber(g_cfg.fixedSLPriceDist) || g_cfg.fixedSLPriceDist <= 0.0))
     { outError = "FixedSLPriceDistance must be positive"; return false; }
   if(g_cfg.slMode == SL_DYNAMIC_CANDLE_BUFFER && (!MathIsValidNumber(g_cfg.dynamicBufferPct) || g_cfg.dynamicBufferPct <= 0.0))
     { outError = "DynamicBufferPercent must be positive"; return false; }
   if(EnableMaximumGroupRisk && (!MathIsValidNumber(MaximumGroupRiskMoney) || MaximumGroupRiskMoney <= 0.0))
     { outError = "MaximumGroupRiskMoney must be positive when enabled"; return false; }
   if(MaximumConsecutiveLosingGroups < 1)
     { outError = "MaximumConsecutiveLosingGroups must be >= 1"; return false; }
   if(!MathIsValidNumber(g_cfg.commissionPerLotRT) || g_cfg.commissionPerLotRT < 0.0)
     { outError = "CommissionPerLotRoundTrip cannot be negative"; return false; }
   if(!MathIsValidNumber(g_cfg.slippagePointsPerSide) || g_cfg.slippagePointsPerSide < 0.0)
     { outError = "SlippagePointsPerSide cannot be negative"; return false; }
   if(PullbackTrendBars < 1 || PullbackTrendBars > 30)
     { outError = "PullbackTrendBars must be between 1 and 30"; return false; }
   if(!MathIsValidNumber(PullbackTouchATRMult) || PullbackTouchATRMult < 0.0)
     { outError = "PullbackTouchATRMult cannot be negative"; return false; }
   if(SessionStartHour < 0 || SessionStartHour > 23 || SessionEndHour < 0 || SessionEndHour > 23)
     { outError = "SessionStartHour/EndHour must be between 0 and 23"; return false; }
   return true;
  }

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
void RefreshDashboard(void)
  {
   if(g_isTester && !g_isVisualTester)
      return;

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
void RejectOpportunity(const long oppId,
                       const SCrossoverSignal &sig,
                       const SCandleQualityDiagnostics &candleDiag,
                       const STrendDiagnostics &trendDiag,
                       const SVolatilityDiagnostics &volDiag,
                       const double dynamicBuffer,
                       const double stopLoss,
                       const double plannedRisk,
                       const double portfolioOpenRisk,
                       const bool pullbackUsed,
                       const int pullbackBarsWaited,
                       const string reason)
  {
   g_perf.RecordOpportunityRejected(reason);

   SOpportunityGroup rej;
   rej.opportunityId            = oppId;
   rej.direction                = sig.direction;
   rej.signalCandleTime         = sig.signalCandleTime;
   rej.entryTime                = 0;
   rej.pullbackUsed             = pullbackUsed;
   rej.pullbackBarsWaited       = pullbackBarsWaited;
   rej.emaValue                 = sig.latestEMA;
   rej.previousEMA              = sig.previousEMA;
   rej.previousClose            = sig.previousClose;
   rej.latestClose              = sig.latestClose;
   rej.crossoverHigh            = sig.crossoverHigh;
   rej.crossoverLow             = sig.crossoverLow;
   rej.crossoverBody            = sig.crossoverBody;
   rej.bodyToRangeRatio         = candleDiag.bodyToRangeRatio;
   rej.rangeToATRRatio          = candleDiag.rangeToATRRatio;
   rej.prevCandleDir            = sig.prevCandleDir;
   rej.atr14                    = volDiag.atrValue;
   rej.atrRelRatio              = volDiag.atrRelativeRatio;
   rej.entryToEMA_ATR           = volDiag.entryToEMA_ATR;
   rej.emaSlopeN                = trendDiag.emaSlopeN;
   rej.m15Close                 = trendDiag.m15Close;
   rej.m15EMA50                 = trendDiag.m15EMA50;
   rej.h1Close                  = trendDiag.h1Close;
   rej.h1EMA50                  = trendDiag.h1EMA50;
   rej.dynamicBuffer            = dynamicBuffer;
   rej.stopLoss                 = stopLoss;
   rej.expectedTradeCount       = 0;
   rej.plannedGroupRisk         = plannedRisk;
   rej.portfolioOpenRiskAtEntry = portfolioOpenRisk;
   rej.actualGroupGrossPL       = 0.0;
   rej.actualGroupCommission    = 0.0;
   rej.actualGroupSwap          = 0.0;
   rej.actualGroupNetPL         = 0.0;
   rej.closeTime                = 0;
   rej.closedTradesCount        = 0;
   rej.resultClass              = GROUP_REJECTED;
   rej.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   rej.rejectionReason          = reason;

   for(int i = 0; i < MAX_GROUP_TRADES; i++)
     {
      rej.tradeIds[i]    = 0;
      rej.entryPrices[i] = 0.0;
      rej.takeProfits[i] = 0.0;
      rej.lotSizes[i]    = 0.0;
     }

   g_csv.LogOpportunity(rej);
   g_csv.LogEvent("OPPORTUNITY_REJECTED", oppId, SignalDirectionToString(sig.direction) + " | " + reason);
   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalCandleTime,
                                sig.crossoverLow, sig.crossoverHigh, stopLoss, 0.0, false, reason);

   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
void CancelPendingPullbackLogged(const string reason)
  {
   SPendingPullback cancelled;
   if(g_pullback.ConsumeCancel(cancelled))
     {
      RejectOpportunity(cancelled.opportunityId, cancelled.signal, cancelled.candleDiag,
                        cancelled.trendDiag, cancelled.volDiag, cancelled.dynamicBuffer,
                        cancelled.stopLoss, 0.0, 0.0, true, cancelled.barsElapsed, reason);
     }
  }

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
         g_csv.LogClosedTrade(closedTrades[i]);
         g_csv.LogEvent("TRADE_CLOSED",
                        closedTrades[i].groupId,
                        "TradeID=" + IntegerToString(closedTrades[i].tradeId) +
                        " Reason=" + closedTrades[i].closeReason +
                        " ClosePrice=" + DoubleToString(closedTrades[i].closePrice, _Digits) +
                        " Swap=" + DoubleToString(closedTrades[i].swap, 2) +
                        " NetPL=" + DoubleToString(closedTrades[i].netPL, 2));

         SOpportunityGroup finalizedGroup;
         bool didFinalize   = false;
         bool triggeredStop = false;
         g_groups.OnTradeClosed(closedTrades[i], finalizedGroup, didFinalize, triggeredStop);

         if(didFinalize)
           {
            g_perf.RecordGroupFinalized(finalizedGroup);
            g_csv.LogOpportunity(finalizedGroup);
            g_csv.LogEvent("GROUP_CLOSED",
                           finalizedGroup.opportunityId,
                           "Result=" + GroupResultToString(finalizedGroup.resultClass) +
                           " NetPL=" + DoubleToString(finalizedGroup.actualGroupNetPL, 2) +
                           " ConsecLosses=" + IntegerToString(finalizedGroup.consecutiveLossCountAfter));

            if(triggeredStop)
              {
               string stopMsg = "New entries stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                                " consecutive losing groups. Manual restart required.";
               Print("[XAUUSD_EMA50_Phase3EA] ", stopMsg);
               g_csv.LogEvent("LOSS_LIMIT_STOP", finalizedGroup.opportunityId, stopMsg);
              }
           }
        }

      if(!g_isTester)
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
     }

   //--- Include unrealized floating P/L in drawdown tracking whenever trades are open or closed
   if(closedCount > 0 || g_paperEngine.GetOpenTradeCount() > 0)
      g_perf.UpdateEquityDrawdown(g_paperEngine.GetTotalFloatingPL());
  }

//+------------------------------------------------------------------+
bool ComputeTradeLevels(const SCrossoverSignal &sig,
                        const double entryPrice,
                        STradeLevels &outLevels)
  {
   if(g_cfg.slMode == SL_FIXED_PRICE_DISTANCE)
      return BuildAndValidateFixedPriceLevels(_Symbol, sig.direction, entryPrice,
                                              g_cfg.fixedSLPriceDist, g_cfg.riskRewardRatio, outLevels);

   return BuildAndValidateTradeLevels(_Symbol, sig.direction, entryPrice,
                                      sig.crossoverHigh, sig.crossoverLow,
                                      g_cfg.dynamicBufferPct, g_cfg.riskRewardRatio, outLevels);
  }

//+------------------------------------------------------------------+
void ExecuteGroupEntry(const long oppId,
                       const SCrossoverSignal &sig,
                       const SCandleQualityDiagnostics &candleDiag,
                       const STrendDiagnostics &trendDiag,
                       const SVolatilityDiagnostics &signalVolDiag,
                       const MqlTick &tick,
                       const bool pullbackUsed,
                       const int pullbackBarsWaited)
  {
   SPerformanceStats st;
   g_perf.GetStats(st);

   //--- Entry quote + adverse slippage simulation
   double rawQuote   = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double entryPrice = g_riskMgr.ApplyEntrySlippage(sig.direction, rawQuote);

   int    n = g_cfg.tradesPerOpportunity;
   double entryPrices[];
   double takeProfits[];
   ArrayResize(entryPrices, n);
   ArrayResize(takeProfits, n);

   STradeLevels firstLevels;
   if(!ComputeTradeLevels(sig, entryPrice, firstLevels))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, signalVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss, 0.0, 0.0,
                        pullbackUsed, pullbackBarsWaited, firstLevels.rejectReason);
      return;
     }

   for(int i = 0; i < n; i++)
     {
      entryPrices[i] = NormalizePriceToTick(_Symbol, entryPrice);
      takeProfits[i] = firstLevels.takeProfit;
     }

   //--- Evaluate single-group risk & loss-streak circuit breaker
   SGroupRiskCheck riskCheck;
   if(!g_riskMgr.EvaluateOpportunityRisk(sig.direction, g_cfg.lotSizePerTrade, n,
                                         entryPrices, firstLevels.stopLoss,
                                         g_groups.GetConsecutiveLosingGroups(),
                                         g_groups.IsStoppedByLossLimit(), riskCheck))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, signalVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, 0.0,
                        pullbackUsed, pullbackBarsWaited, riskCheck.rejectReason);
      return;
     }

   //--- Evaluate PortfolioRiskManager (concurrency, candle risk cap, portfolio risk cap, daily loss, DD)
   SPortfolioCheckResult portRes;
   if(!g_portfolioRisk.EvaluatePortfolioEntry(sig.direction, riskCheck.totalGroupRiskMoney,
                                              g_groups, g_paperEngine, g_riskMgr,
                                              st.totalRealizedNetPL, g_paperEngine.GetTotalFloatingPL(),
                                              st.maxDrawdownMoney, portRes))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, signalVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, portRes.currentOpenRiskMoney,
                        pullbackUsed, pullbackBarsWaited, portRes.rejectReason);
      return;
     }

   //--- Re-evaluate ATR / EMA distance at actual entry price if enabled
   SVolatilityDiagnostics entryVolDiag;
   if(!g_volFilter.Evaluate(sig, entryPrices[0], firstLevels.stopLoss, entryVolDiag))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, entryVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, portRes.currentOpenRiskMoney,
                        pullbackUsed, pullbackBarsWaited, entryVolDiag.rejectReason);
      return;
     }

   double spreadPoints = 0.0;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point > 0.0) spreadPoints = (tick.ask - tick.bid) / point;

   datetime entryTime = (tick.time > 0) ? tick.time : TimeCurrent();
   long createdIds[];
   string engineErr = "";
   if(!g_paperEngine.OpenSimulatedGroup(oppId, sig.direction, n, riskCheck.normalizedLotPerTrade,
                                        entryPrices, firstLevels.stopLoss, takeProfits,
                                        entryTime, spreadPoints, createdIds, engineErr))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, entryVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, portRes.currentOpenRiskMoney,
                        pullbackUsed, pullbackBarsWaited, engineErr);
      return;
     }

   SOpportunityGroup grp;
   grp.opportunityId             = oppId;
   grp.direction                 = sig.direction;
   grp.signalCandleTime          = sig.signalCandleTime;
   grp.entryTime                 = entryTime;
   grp.pullbackUsed              = pullbackUsed;
   grp.pullbackBarsWaited        = pullbackBarsWaited;
   grp.emaValue                  = sig.latestEMA;
   grp.previousEMA               = sig.previousEMA;
   grp.previousClose             = sig.previousClose;
   grp.latestClose               = sig.latestClose;
   grp.crossoverHigh             = sig.crossoverHigh;
   grp.crossoverLow              = sig.crossoverLow;
   grp.crossoverBody             = sig.crossoverBody;
   grp.bodyToRangeRatio          = candleDiag.bodyToRangeRatio;
   grp.rangeToATRRatio           = candleDiag.rangeToATRRatio;
   grp.prevCandleDir             = sig.prevCandleDir;
   grp.atr14                     = entryVolDiag.atrValue;
   grp.atrRelRatio               = entryVolDiag.atrRelativeRatio;
   grp.entryToEMA_ATR            = entryVolDiag.entryToEMA_ATR;
   grp.emaSlopeN                 = trendDiag.emaSlopeN;
   grp.m15Close                  = trendDiag.m15Close;
   grp.m15EMA50                  = trendDiag.m15EMA50;
   grp.h1Close                   = trendDiag.h1Close;
   grp.h1EMA50                   = trendDiag.h1EMA50;
   grp.dynamicBuffer             = firstLevels.dynamicBuffer;
   grp.stopLoss                  = firstLevels.stopLoss;
   grp.expectedTradeCount        = n;
   grp.plannedGroupRisk          = riskCheck.totalGroupRiskMoney;
   grp.portfolioOpenRiskAtEntry  = portRes.projectedOpenRiskMoney;
   grp.actualGroupGrossPL        = 0.0;
   grp.actualGroupCommission     = 0.0;
   grp.actualGroupSwap           = 0.0;
   grp.actualGroupNetPL          = 0.0;
   grp.closeTime                 = 0;
   grp.closedTradesCount         = 0;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   grp.rejectionReason           = "";

   for(int i = 0; i < MAX_GROUP_TRADES; i++)
     {
      if(i < n)
        {
         grp.tradeIds[i]    = createdIds[i];
         grp.entryPrices[i] = entryPrices[i];
         grp.takeProfits[i] = takeProfits[i];
         grp.lotSizes[i]    = riskCheck.normalizedLotPerTrade;
        }
      else
        {
         grp.tradeIds[i]    = 0;
         grp.entryPrices[i] = 0.0;
         grp.takeProfits[i] = 0.0;
         grp.lotSizes[i]    = 0.0;
        }
     }

   g_groups.RegisterActiveGroup(grp);
   g_perf.RecordOpportunityAccepted();
   g_csv.LogEvent("GROUP_OPENED", oppId,
                  SignalDirectionToString(sig.direction) +
                  " Trades=" + IntegerToString(n) +
                  " Entry=" + DoubleToString(entryPrices[0], _Digits) +
                  " SL=" + DoubleToString(firstLevels.stopLoss, _Digits) +
                  " TP=" + DoubleToString(takeProfits[0], _Digits) +
                  " Risk=$" + DoubleToString(riskCheck.totalGroupRiskMoney, 2));

   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalCandleTime,
                                sig.crossoverLow, sig.crossoverHigh,
                                firstLevels.stopLoss, takeProfits[0], true, "");

   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
void HandleCrossoverSignal(const SCrossoverSignal &sig, const MqlTick &tick)
  {
   //--- Never silently drop an active pending pullback when a newer signal arrives
   if(g_pullback.HasPending())
      CancelPendingPullbackLogged("Pullback superseded by newer crossover signal");

   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalCandleTime);

   SCandleQualityDiagnostics candleDiag;
   candleDiag.passed           = false;
   candleDiag.bodyToRangeRatio = sig.bodyToRangeRatio;
   candleDiag.rangeToATRRatio  = 0.0;
   candleDiag.rejectReason     = "";

   STrendDiagnostics trendDiag;
   trendDiag.passed       = false;
   trendDiag.emaSlopeN    = 0.0;
   trendDiag.m15Close     = 0.0;
   trendDiag.m15EMA50     = 0.0;
   trendDiag.h1Close      = 0.0;
   trendDiag.h1EMA50      = 0.0;
   trendDiag.rejectReason = "";

   SVolatilityDiagnostics volDiag;
   volDiag.passed           = false;
   volDiag.atrReady         = false;
   volDiag.atrValue         = 0.0;
   volDiag.atrRelativeRatio = 0.0;
   volDiag.entryToEMADist   = 0.0;
   volDiag.entryToEMA_ATR   = 0.0;
   volDiag.slDistToEMA_ATR  = 0.0;
   volDiag.rejectReason     = "";

   double plannedEntry = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;

   //--- 1. Master switches
   if(!EnablePaperTrading)
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "Paper trading disabled (EnablePaperTrading=false)");
      return;
     }

   if(!EnableTrading)
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "New entries paused (EnableTrading=false)");
      return;
     }

   //--- 2. Circuit breaker check
   if(g_groups.IsStoppedByLossLimit())
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "Stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                        " consecutive losing groups");
      return;
     }

   //--- 2b. Optional server-hour session filter & broker spread spike guard
   if(EnableSessionFilter)
     {
      MqlDateTime sdt;
      TimeToStruct(sig.signalCandleTime, sdt);
      bool inSession = (SessionStartHour <= SessionEndHour)
                       ? (sdt.hour >= SessionStartHour && sdt.hour <= SessionEndHour)
                       : (sdt.hour >= SessionStartHour || sdt.hour <= SessionEndHour);
      if(!inSession)
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                           "Outside session window (Hour=" + IntegerToString(sdt.hour) + ")");
         return;
        }
     }

   if(g_cfg.enableMaxSpreadFilter && g_cfg.maxAllowedSpreadPoints > 0.0)
     {
      double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      double curSpreadPts = (pt > 0.0) ? ((tick.ask - tick.bid) / pt) : 0.0;
      if(curSpreadPts > g_cfg.maxAllowedSpreadPoints)
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                           "Spread (" + DoubleToString(curSpreadPts, 1) + " pts) > cap (" +
                           DoubleToString(g_cfg.maxAllowedSpreadPoints, 1) + " pts)");
         return;
        }
     }

   //--- 3. Structural or fixed SL validation on signal close
   STradeLevels baseLvls;
   if(!ComputeTradeLevels(sig, plannedEntry, baseLvls))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, baseLvls.rejectReason);
      return;
     }

   //--- 4. Volatility & ATR diagnostics (also supplies ATR14 to CandleQualityFilter)
   if(!g_volFilter.Evaluate(sig, plannedEntry, baseLvls.stopLoss, volDiag))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, volDiag.rejectReason);
      return;
     }

   //--- 5. Candle quality filter (Body/Range >= 0.50 + optional ATR-normalized range)
   if(!g_candleFilter.Evaluate(sig, volDiag.atrValue, volDiag.atrReady, candleDiag))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, candleDiag.rejectReason);
      return;
     }

   //--- 6. Trend filter (multi-bar M5 slope, M15 EMA50, H1 EMA50)
   if(!g_trendFilter.Evaluate(g_ema, sig.direction, trendDiag))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, trendDiag.rejectReason);
      return;
     }

   //--- 7. Pre-check concurrency slot before queueing pullback so blocked signals log cleanly
   string slotErr = "";
   if(!g_portfolioRisk.CanOpenDirectionSlot(sig.direction, g_groups, slotErr))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, slotErr);
      return;
     }

   //--- 8. Queue exact Phase 2 pullback confirmation or execute immediately
   if(g_pullback.IsEnabled())
     {
      if(!g_pullback.QueueSignal(oppId, sig, candleDiag, trendDiag, volDiag,
                                 plannedEntry, baseLvls.dynamicBuffer, baseLvls.stopLoss))
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                           baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0,
                           "Failed to queue pullback confirmation");
         return;
        }
      g_csv.LogEvent("PULLBACK_QUEUED", oppId,
                     SignalDirectionToString(sig.direction) +
                     " SignalEntry=" + DoubleToString(plannedEntry, _Digits) +
                     " SL=" + DoubleToString(baseLvls.stopLoss, _Digits));
      return;
     }

   ExecuteGroupEntry(oppId, sig, candleDiag, trendDiag, volDiag, tick, false, 0);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   g_isTester       = (bool)MQLInfoInteger(MQL_TESTER);
   g_isVisualTester = (bool)MQLInfoInteger(MQL_VISUAL_MODE);

   ResolveExperimentConfig();

   string inputErr = "";
   if(!ValidateInputs(inputErr))
     {
      Print("[XAUUSD_EMA50_Phase3EA] Input error: ", inputErr);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_ema.Init(_Symbol, g_cfg.timeframe, g_cfg.emaPeriod, 0, MODE_EMA, PRICE_CLOSE))
      return INIT_FAILED;

   if(!g_trendFilter.Init(_Symbol, g_cfg.timeframe, g_cfg.emaPeriod,
                          g_cfg.enableEMASlopeFilter, g_cfg.emaSlopeLookback, MinAlignedSlopePrice,
                          g_cfg.enableM15Filter, g_cfg.enableH1Filter))
      return INIT_FAILED;

   if(!g_volFilter.Init(_Symbol, g_cfg.timeframe, ATRPeriod,
                        EnableATRFilter, MinATRPrice, MaxATRPrice,
                        EnableRelativeATRFilter, ATRBaselineBars, MinRelativeATRRatio, MaxRelativeATRRatio,
                        EnableMaxEMADistFilter, MaxEMADistATRMultiple,
                        g_cfg.enableMaxSLRiskATR, g_cfg.maxSLRiskATRMult,
                        g_cfg.enableATRPercentileFilter, g_cfg.atrPercentileWindow,
                        g_cfg.minATRPercentilePct, g_cfg.maxATRPercentilePct))
      return INIT_FAILED;

   g_candleFilter.Init(g_cfg.enableBodyRatio, g_cfg.minBodyToRangeRatio,
                       g_cfg.enableNormRangeFilter, g_cfg.minRangeATRMult, g_cfg.maxRangeATRMult,
                       EnableAbsRangeFilter, MinAbsRangePrice, MaxAbsRangePrice);

   g_pullback.Init(_Symbol, g_cfg.timeframe, g_cfg.pullbackMode,
                   g_cfg.pullbackRetracePct, g_cfg.pullbackExpiryBars);

   g_riskMgr.Init(_Symbol, EnableMaximumGroupRisk, MaximumGroupRiskMoney,
                  MaximumConsecutiveLosingGroups, g_cfg.commissionPerLotRT,
                  g_cfg.slippagePointsPerSide, g_cfg.simulateSwap);

   g_portfolioRisk.Init(g_cfg.concurrencyMode, g_cfg.maxSimultaneousGroups,
                        g_cfg.maxSameDirGroups, g_cfg.maxOppositeDirGroups,
                        g_cfg.enablePortfolioRiskCap, g_cfg.maxPortfolioOpenRiskMoney,
                        EnableMaxCandleRisk, MaxCandleRiskMoney,
                        EnableMaxDailyLoss, MaxDailyLossMoney,
                        EnableMaxAccountDrawdown, MaxAccountDrawdownMoney);

   g_paperEngine.Init(_Symbol, g_cfg.commissionPerLotRT, 1);
   g_groups.Init(MaximumConsecutiveLosingGroups, 1, 0, false);
   g_perf.Reset();
   g_signal.Init(_Symbol, g_cfg.timeframe, 0, (ENUM_ENTRY_SIGNAL_MODE)g_cfg.entrySignalMode,
                 g_cfg.pbTrendBars, g_cfg.pbTouchATRMult, g_cfg.pbRequireReject);

   g_csv.Init(_Symbol, g_cfg.timeframe, g_cfg.experimentId, g_isTester);
   g_persist.Init(g_csv.GetFolder());

   if(!g_isTester)
     {
      datetime restoredBarTime = 0;
      if(g_persist.LoadState(g_paperEngine, g_groups, g_perf, restoredBarTime))
         g_signal.SetLastEvaluatedBarTime(restoredBarTime);

      if(ResetConsecutiveLossStop && UninitializeReason() != REASON_CHARTCHANGE &&
         (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
        {
         g_groups.ManualResetStopState();
         g_csv.LogEvent("MANUAL_RESET", 0, "Manual reset of consecutive loss stop");
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
        }
     }

   g_dashboard.Init(ChartID(), _Symbol, g_cfg.timeframe, g_cfg.experimentId,
                    (!g_isTester || g_isVisualTester));
   g_csv.LogEvent("INIT", 0, "Phase 3 EA initialized | Exp=" + g_cfg.experimentId);
   RefreshDashboard();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(!g_isTester)
      g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());

   g_csv.FlushAll();
   g_csv.CloseAll();
   g_dashboard.DestroyPanel();
   if(reason == REASON_REMOVE || reason == REASON_PROGRAM)
      g_dashboard.DestroyAllMarkers();

   g_volFilter.Deinit();
   g_trendFilter.Deinit();
   g_ema.Deinit();
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;

   if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid <= 0.0 || tick.ask <= 0.0 || tick.ask < tick.bid || tick.time <= 0)
      return;

   SPerformanceStats st;
   g_perf.GetStats(st);
   g_portfolioRisk.OnNewTickOrDay(tick.time, st.totalRealizedNetPL);

   //--- 1. Monitor active simulated trades
   ProcessOpenSimulatedPositions(tick);

   //--- 2. Process pending pullback confirmation
   if(g_pullback.IsEnabled() && g_pullback.HasPending())
     {
      string slotErr = "";
      SPendingPullback pbPeek = g_pullback.GetPendingCopy();
      if(!EnablePaperTrading || !EnableTrading || g_groups.IsStoppedByLossLimit())
         CancelPendingPullbackLogged("Pullback cancelled: trading halted or paused while pending");
      else if(!g_portfolioRisk.CanOpenDirectionSlot(pbPeek.signal.direction, g_groups, slotErr))
         CancelPendingPullbackLogged("Pullback cancelled: " + slotErr);
      else
        {
         SPendingPullback pb;
         string cancelReason = "";
         int pbStatus = g_pullback.CheckTick(tick, iTime(_Symbol, g_cfg.timeframe, 0), pb, cancelReason);
         if(pbStatus == 1)
           {
            ExecuteGroupEntry(pb.opportunityId, pb.signal, pb.candleDiag,
                              pb.trendDiag, pb.volDiag, tick, true, pb.barsElapsed);
           }
         else if(pbStatus == -1)
           {
            RejectOpportunity(pb.opportunityId, pb.signal, pb.candleDiag,
                              pb.trendDiag, pb.volDiag, pb.dynamicBuffer, pb.stopLoss,
                              0.0, 0.0, true, pb.barsElapsed, cancelReason);
           }
        }
     }

   //--- 3. Evaluate completed-candle EMA50 signal (Crossover OR Step 3 Pure Pullback Bounce)
   double bar1ATR = 0.0;
   if(g_cfg.entrySignalMode != (int)ENTRY_SIGNAL_CROSSOVER && g_cfg.pbTouchATRMult > 0.0)
      g_volFilter.GetBar1ATR(bar1ATR);

   SCrossoverSignal sig;
   bool hasSignal = g_signal.Evaluate(g_ema, sig, bar1ATR);
   if(sig.validData && sig.isNewBar)
     {
      g_lastDisplayedEMA = sig.latestEMA;
      if(hasSignal)
         HandleCrossoverSignal(sig, tick);
      else if(!g_isTester)
         g_persist.SaveState(g_paperEngine, g_groups, g_perf, g_signal.GetLastEvaluatedBarTime());
     }
   else if(g_lastDisplayedEMA <= 0.0 && sig.validData)
     {
      double latestEMA = 0.0, prevEMA = 0.0;
      string emaReason = "";
      if(g_ema.GetCompletedPair(latestEMA, prevEMA, emaReason))
         g_lastDisplayedEMA = latestEMA;
     }

   RefreshDashboard();
  }

//+------------------------------------------------------------------+
double OnTester()
  {
   g_csv.FlushAll();

   SPerformanceStats st;
   g_perf.GetStats(st);

   int closedGroups = st.winningOpportunities + st.losingOpportunities + st.breakevenOpportunities;
   double winRate = (closedGroups > 0) ? ((double)st.winningOpportunities / (double)closedGroups * 100.0) : 0.0;
   double expectancy = (closedGroups > 0) ? (st.totalRealizedNetPL / (double)closedGroups) : 0.0;
   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();

   Print("========== XAUUSD EMA50 PHASE 3 EA [" + g_cfg.experimentId + "] - TESTER SUMMARY ==========");
   Print("Opportunities Total/Acc/Rej: ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Groups Win/Loss/BE/Pending:  ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount(),
         " | WinRate=", DoubleToString(winRate, 2), "%");
   Print("Simulated Trades Closed/Open:", st.closedSimulatedPositions, "/", g_paperEngine.GetOpenTradeCount());
   Print("Total Gross P/L:             ", DoubleToString(st.totalRealizedGrossPL, 2));
   Print("Total Commission:            ", DoubleToString(st.totalCommission, 2));
   Print("Total Swap:                  ", DoubleToString(st.totalSwap, 2));
   Print("Total Net P/L (Trades):      ", DoubleToString(st.totalRealizedNetPL, 2));
   Print("Total Net P/L (Groups):      ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2));
   Print("Expectancy ($/Group):        ", DoubleToString(expectancy, 2));
   Print("Reconciliation Diff (T-G):   ", DoubleToString(diff, 4));
   Print("Max Floating Drawdown ($):   ", DoubleToString(st.maxDrawdownMoney, 2));
   Print("Max Closed Drawdown ($):     ", DoubleToString(st.maxClosedDrawdownMoney, 2));
   Print("Final Consecutive Losses:    ", g_groups.GetConsecutiveLosingGroups(),
         " | Stopped: ", (g_groups.IsStoppedByLossLimit() ? "YES" : "NO"));
   Print("===================================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
