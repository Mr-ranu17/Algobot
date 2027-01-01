//+------------------------------------------------------------------+
//|                                       XAUUSD_EMA50_Phase4EA.mq5  |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.3   |
//|   Independent EMA50 EA preserving all 12 presets + Custom 0      |
//|   Dual-Mode: EXEC_PAPER_TRADING (default) & EXEC_BROKER_ORDERS   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property description "Phase 5 EMA50 EA: Demo-locked Hedge CTrade execution, execution quality telemetry, R1-R8 recovery, all 12 Phase 3 presets + Profiles 1..4."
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
#include "..\Include\Control\MobileControlBridge.mqh"
#include "..\Include\Control\NotificationManager.mqh"

#include "..\Include\Strategies\EMA50\EMAIndicator.mqh"
#include "..\Include\Strategies\EMA50\CrossoverSignal.mqh"
#include "..\Include\Strategies\EMA50\DynamicStopLoss.mqh"
#include "..\Include\Strategies\EMA50\CandleQualityFilter.mqh"
#include "..\Include\Strategies\EMA50\VolatilityFilter.mqh"
#include "..\Include\Strategies\EMA50\TrendFilter.mqh"
#include "..\Include\Strategies\EMA50\PullbackEntry.mqh"
#include "..\Include\Strategies\EMA50\ExperimentConfig.mqh"

//+------------------------------------------------------------------+
//| EA Inputs                                                        |
//+------------------------------------------------------------------+
input group "=== Phase 5 Execution Mode & Broker Safety ==="
input ENUM_EXECUTION_MODE ExecutionMode              = EXEC_PAPER_TRADING;    // Default ALWAYS Paper Trading (0=Paper, 1=Broker)
input bool                AllowRealAccountExecution  = false;                 // Safety lock: MUST remain false in Phase 5
input bool                RequireDemoAccountOnly     = true;                  // Phase 5 Guard: ONLY Demo accounts permitted in Broker mode
input long                MagicNumber                = P4_MAGIC_EMA50_DEFAULT;// Independent MagicNumber namespace for EMA50 EA
input ulong               BrokerDeviationPoints      = 30;                    // Max price deviation (points) for CTrade orders
input int                 MaxOrderRetryAttempts      = 2;                     // Bounded retries ONLY on non-executed requotes
input double              MinFreeMarginReserveMoney  = 50.0;                  // Min free margin reserve ($) after batch open
input double              MinFreeMarginReservePct    = 10.0;                  // Min free margin reserve (% of equity) after batch open

input group "=== Phase 5B Mobile & Desktop Remote Control ==="
input bool                EnableRemoteControlBridge  = true;                  // Enable Mobile + Desktop JSON control bridge
input double              RemoteMinLotSize           = 0.01;                  // Min lot size allowed from Mobile/Desktop UI
input double              RemoteMaxLotSize           = 0.10;                  // Max safety lot cap allowed from Mobile/Desktop UI
input int                 RemoteControlPollSeconds   = 2;                     // OnTimer poll interval (seconds)
input bool                EnablePushNotifications    = true;                  // Send native MT5 mobile push notifications

enum ENUM_EMA50_TRADING_PROFILE
  {
   PROFILE_CUSTOM_MANUAL             = 0, // 0. Custom / Manual (Use all manual Session, Liquidity & R:R inputs)
   PROFILE_INDIVIDUAL_24H            = 1, // 1. Individual 24h Normal (Unfiltered Preset 1..12 / Custom)
   PROFILE_INDIVIDUAL_EXCLUDE_LONDON = 2, // 2. [Best #1] Individual - Exclude London 10:00-14:59 EET (+$2,963 Paper / +$3,212 Brk)
   PROFILE_HYBRID_LONDON_SWEEP       = 3, // 3. [Best #2 Hybrid] Normal + London 10:00-14:59 EMA50+Sweep 1.50 (+$2,942 / +$3,200 Brk)
   PROFILE_HYBRID_PURE_SWEEP         = 4, // 4. [High-Freq Hybrid] Normal + London 10:00-14:59 Pure Sweeps 1.50 (+$2,851 / 902 tr)
   PROFILE_LONDON_LIQUIDITY_ONLY     = 5  // 5. London Liquidity Only (10:00-14:59 EET Stop-Sweep Gate, 1.50 RR)
  };

input group "=== Strategy Preset Selection & Master Switches ==="
input ENUM_EMA50_TRADING_PROFILE TradingProfile      = PROFILE_INDIVIDUAL_EXCLUDE_LONDON; // Mode: Manual (0), Individual (1-2), Hybrid (3-4)
input ENUM_P3_EXPERIMENT_PRESET  ExperimentPreset    = P3_PRESET_SCALP_A35_B15; // Select Strategy Preset (1..12) or 0 for Custom Inputs
input string          ExperimentID                   = "A35-B15-075";           // Experiment / Tag identifier in CSV logs
input bool            EnablePaperTrading             = true;            // Master ON/OFF for internal paper engine (when ExecutionMode=PAPER)
input bool            EnableTrading                  = true;            // Master ON/OFF (Turn OFF during high-impact news; keeps open trades safe!)

input group "=== Strategy, Signal & Position Settings ==="
input ENUM_TIMEFRAMES Timeframe                      = PERIOD_M5;       // Evaluation timeframe (Custom Preset 0)
input int             EMAPeriod                      = 50;              // Built-in EMA period
input double          LotSizePerTrade                = 0.01;            // Lot size per trade (ALWAYS user controlled!)
input int             TradesPerOpportunity           = 3;               // Trades per opportunity group (default 3)
input ENUM_SL_MODE    StopLossMode                   = SL_DYNAMIC_CANDLE_BUFFER; // Fixed $ distance or Dynamic candle buffer
input double          FixedSLPriceDistance           = 1.00;            // Fixed SL price distance from entry ($1.00 default)
input bool            UseCustomManualRR              = false;           // True = override Preset R:R with manual RiskRewardRatio below
input double          RiskRewardRatio                = 3.0;             // Manual R:R multiple (used when Preset=0 or UseCustomManualRR=true)
input double          DynamicBufferPercent           = 5.0;             // Structural candle buffer (%) for Custom Preset 0

input group "=== Candle Quality & Volatility Filters ==="
input bool            EnableBodyRatioFilter          = true;            // Body/Range >= threshold
input double          MinBodyToRangeRatio            = 0.50;            // Minimum Body/Range ratio
input bool            EnableNormRangeFilter          = false;           // Normalize range by ATR(14)
input double          MinRangeATRMultiple            = 0.50;            // Min CrossoverRange / ATR
input double          MaxRangeATRMultiple            = 2.50;            // Max CrossoverRange / ATR (0 = no upper cap)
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
input ENUM_PULLBACK_MODE PullbackMode                = PB_RETRACE_PCT_OF_RISK; // Pullback confirmation mode
input double          PullbackRetracePct             = 25.0;            // Retracement % of |SignalEntry - SL|
input int             PullbackExpiryBars             = 3;               // Expiry window in bars

input group "=== Concurrency, Risk & Circuit Breaker ==="
input ENUM_CONCURRENCY_MODE ConcurrencyMode          = CONCURRENCY_PORTFOLIO_CAP; // Sliding group concurrency mode
input int             MaxSimultaneousGroups          = 3;               // Up to 3 active groups (sliding 3-slot rule)
input int             MaxSameDirGroups               = 1;               // Max active groups in same direction (Dir-Restricted mode)
input int             MaxOppositeDirGroups           = 1;               // Max active groups in opposite direction (Dir-Restricted mode)
input bool            EnableMaximumGroupRisk         = false;           // Single-group planned loss cap
input double          MaximumGroupRiskMoney          = 50.0;            // Max planned loss per group ($)
input bool            EnablePortfolioOpenRiskCap     = false;           // Strategy portfolio open SL risk cap
input double          MaxPortfolioOpenRiskMoney      = 100.0;           // Max total open SL risk for this EA ($)
input bool            EnableSharedCrossEARiskCap     = false;           // Shared account open-risk cap across managed Phase 4 EAs
input double          MaxSharedAccountOpenRiskMoney  = 200.0;           // Max combined open SL risk across EMA50 + Scalp + VWAP ($)
input bool            EnableMaxCandleRisk            = false;           // Outlier candle planned loss cap
input double          MaxCandleRiskMoney             = 75.0;            // Max structural candle group risk ($)
input bool            EnableMaxDailyLoss             = false;           // Daily realized+floating loss cap
input double          MaxDailyLossMoney              = 150.0;           // Max daily loss ($)
input bool            EnableMaxAccountDrawdown       = false;           // Max floating account DD halt
input double          MaxAccountDrawdownMoney        = 500.0;           // Max account drawdown ($)
input int             MaximumConsecutiveLosingGroups = 3;               // Consecutive losing groups before stop
input bool            ResetConsecutiveLossStop       = false;           // Manual restart flag

input group "=== Simulation Costs (Paper Mode) ==="
input double          CommissionPerLotRoundTrip      = 7.0;             // $7/lot round-trip baseline in Paper mode
input double          SlippagePointsPerSide          = 0.0;             // Adverse slippage per fill/exit in Paper mode (points)
input bool            SimulateOvernightSwap          = true;            // Accrue overnight swap in Paper mode

input group "=== Entry Signal Mode (Crossover vs Pullback Bounce) ==="
input ENUM_ENTRY_SIGNAL_MODE EntrySignalMode         = ENTRY_SIGNAL_CROSSOVER; // Crossover vs Pure Pullback Bounce
input int                    PullbackTrendBars       = 5;                      // Prior closed bars on trend side of EMA50
input double                 PullbackTouchATRMult    = 0.0;                    // Max ATR distance to EMA50 touch (0=strict wick)
input bool                   PullbackRequireReject   = true;                   // Require bullish/bearish bounce close candle

input group "=== Session & Broker Spread Protection ==="
input bool            EnableSessionFilter            = false;           // Restrict entries to server hour range
input bool            InvertSessionFilter            = false;           // False=allow [Start..End], True=EXCLUDE/block [Start..End]
input int             SessionStartHour               = 0;               // Start hour inclusive (0..23)
input int             SessionEndHour                 = 7;               // End hour inclusive (0..23)
input bool            EnableMaxSpreadFilter          = false;           // Protect against abnormal spread spikes
input double          MaxAllowedSpreadPoints         = 50.0;            // Max entry spread in points

enum ENUM_LIQUIDITY_MODE
  {
   LIQ_OFF                     = 0, // Off (Default)
   LIQ_REQUIRE_SWEEP           = 1, // Require fresh opposing-stop sweep in last N bars (all hours)
   LIQ_BLOCK_INTO_POOL         = 2, // Block signal jammed < X*ATR before unswept N-bar swing H/L
   LIQ_REQUIRE_SWEEP_IN_LONDON = 3  // Require sweep only during SessionStart..SessionEnd (e.g. 10-14 London chop)
  };

input group "=== Phase 4.9 Research Experiments (OFF by Default) ==="
input bool            EnableRejectionWickFilter      = false;           // Require rejection wick >= MinRejectionWickRatio * Range
input double          MinRejectionWickRatio          = 0.35;            // Lower wick/Range (BUY) or Upper wick/Range (SELL)
input ENUM_LIQUIDITY_MODE LiquidityMode              = LIQ_OFF;         // Native OHLC liquidity sweep / pool filter
input int             LiquiditySwingLookback         = 24;              // Prior completed bars defining swing H/L
input int             LiquiditySweepFreshBars        = 6;               // Lookback bars to check for completed liquidity sweep
input double          LiquidityPoolMinRoomATR        = 0.40;            // Min distance in ATR before opposing swing H/L
input bool            EnableSLReverseExperiment      = false;           // [PAPER ONLY] Open 1x fixed-lot opposite SAR trade when group hits SL
input double          SLReverseRR                    = 1.00;            // Stop-and-Reverse R:R multiple
input double          SLReverseSLATRMult             = 0.0;             // 0 = reuse stopped group's SL distance; >0 = ATR * mult

input group "=== Phase 4.10 Hybrid Normal <-> London Liquidity Switch (OFF by Default) ==="
input bool            EnableLiquidityRegimeSwitch    = false;           // Switch to Liquidity Mode during [LiqRegimeStart..End) & return to Normal after
input int             LiqRegimeStartHour             = 10;              // Window start hour (0..23 Server Time)
input int             LiqRegimeStartMin              = 0;               // Window start min (0..59)
input int             LiqRegimeEndHour               = 15;              // Window end hour exclusive (e.g. 13:00=16:30 IST, 15:00=Overlap, 16:30=Server)
input int             LiqRegimeEndMin                = 0;               // Window end min exclusive (0..59)
input bool            EnablePureLiquiditySweepTrades = false;           // False=EMA50+Sweep Gate in window; True=Pure Swing Stop-Sweep Reversals in window
input double          LiquidityRegimeRR              = 1.50;            // Independent R:R ratio applied inside Liquidity Regime window

//+------------------------------------------------------------------+
//| Modules & Runtime State                                          |
//+------------------------------------------------------------------+
SExperimentConfig       g_cfg;
CEMAIndicator           g_ema;
CCrossoverSignal        g_signal;
CCandleQualityFilter    g_candleFilter;
CVolatilityFilter       g_volFilter;
CTrendFilter            g_trendFilter;
CPullbackEntry          g_pullback;
CRiskManager            g_riskMgr;
CPortfolioRiskManager   g_portfolioRisk;
CPaperExecutionEngine   g_paperEngine;
CBrokerExecutionEngine  g_brokerEngine;
IExecutionEngine       *g_exec = NULL;
CTradeGroupManager      g_groups;
CTradeTransactionManager g_txMgr;
CPositionRecoveryManager g_recovery;
CPerformanceTracker     g_perf;
CCSVLogger              g_csv;
CPersistenceManager     g_persist;
CDashboard              g_dashboard;
CMobileControlBridge    g_ctrlBridge;
CNotificationManager    g_notify;

double                  g_lastDisplayedEMA = 0.0;
bool                    g_isTester         = false;
bool                    g_isVisualTester   = false;
bool                    g_safetyBlocked    = false;
string                  g_safetyBlockMsg   = "";

bool                       g_rtEnableTrading     = true;
ENUM_EMA50_TRADING_PROFILE g_rtTradingProfile    = PROFILE_INDIVIDUAL_EXCLUDE_LONDON;
ENUM_P3_EXPERIMENT_PRESET  g_rtExperimentPreset  = P3_PRESET_SCALP_A35_B15;
double                     g_rtLotSize           = 0.01;
bool                       g_rtUseCustomRR       = false;
double                     g_rtRiskRewardRatio   = 3.0;
datetime                   g_lastStatusPublish   = 0;

struct SPendingSAR
  {
   bool                  active;
   ENUM_SIGNAL_DIRECTION direction;
   double                riskDist;
   double                atr14;
   long                  parentOppId;
  };
SPendingSAR             g_pendingSAR;
long                    g_sarOppIds[];

//+------------------------------------------------------------------+
void ResetPendingSAR(void)
  {
   g_pendingSAR.active      = false;
   g_pendingSAR.direction   = SIGNAL_NONE;
   g_pendingSAR.riskDist    = 0.0;
   g_pendingSAR.atr14       = 0.0;
   g_pendingSAR.parentOppId = 0;
  }

//+------------------------------------------------------------------+
bool IsSAROpportunity(const long oppId)
  {
   int sz = ArraySize(g_sarOppIds);
   for(int i = 0; i < sz; i++)
      if(g_sarOppIds[i] == oppId)
         return true;
   return false;
  }

//+------------------------------------------------------------------+
void RegisterSAROpportunity(const long oppId)
  {
   int sz = ArraySize(g_sarOppIds);
   if(sz > 256)
     {
      ArrayCopy(g_sarOppIds, g_sarOppIds, 0, 1, sz - 1);
      g_sarOppIds[sz - 1] = oppId;
      return;
     }
   ArrayResize(g_sarOppIds, sz + 1);
   g_sarOppIds[sz] = oppId;
  }

struct SResolvedProfile
  {
   bool                enableSession;
   bool                invertSession;
   int                 sessStartHour;
   int                 sessEndHour;
   ENUM_LIQUIDITY_MODE liqMode;
   int                 liqLookback;
   int                 liqFreshBars;
   bool                enableLiqSwitch;
   int                 liqRegStartHour;
   int                 liqRegStartMin;
   int                 liqRegEndHour;
   int                 liqRegEndMin;
   bool                enablePureSweep;
   double              liqRegimeRR;
  };
SResolvedProfile        g_prof;

//+------------------------------------------------------------------+
bool IsInLiquidityRegime(const datetime tm)
  {
   if(!g_prof.enableLiqSwitch || tm <= 0)
      return false;
   MqlDateTime ldt;
   TimeToStruct(tm, ldt);
   int mod = ldt.hour * 60 + ldt.min;
   int s = g_prof.liqRegStartHour * 60 + g_prof.liqRegStartMin;
   int e = g_prof.liqRegEndHour * 60 + g_prof.liqRegEndMin;
   if(s == e) return true;
   return (s < e) ? (mod >= s && mod < e) : (mod >= s || mod < e);
  }

//+------------------------------------------------------------------+
bool DetectPureSweepBar1Signal(const double ema1, SCrossoverSignal &outSig)
  {
   int need = g_prof.liqLookback + 3;
   MqlRates lr[];
   ArrayResize(lr, need);
   ArraySetAsSeries(lr, true); // [0]=Bar1 completed, [1..Lookback]=prior swings
   if(CopyRates(_Symbol, g_cfg.timeframe, 1, need, lr) != need)
      return false;

   double swLow = lr[1].low;
   double swHigh = lr[1].high;
   for(int j = 2; j <= g_prof.liqLookback && j < need; j++)
     {
      if(lr[j].low < swLow)   swLow  = lr[j].low;
      if(lr[j].high > swHigh) swHigh = lr[j].high;
     }

   double rng  = lr[0].high - lr[0].low;
   double body = MathAbs(lr[0].close - lr[0].open);
   if(rng <= 1e-12) return false;

   bool bullSweep = (lr[0].low < swLow)  && (lr[0].close > swLow)  && (lr[0].close > lr[0].open);
   bool bearSweep = (lr[0].high > swHigh) && (lr[0].close < swHigh) && (lr[0].close < lr[0].open);

   if(!bullSweep && !bearSweep) return false;
   if(bullSweep && bearSweep)   return false;

   outSig.direction        = bullSweep ? SIGNAL_BUY : SIGNAL_SELL;
   outSig.signalCandleTime = lr[0].time;
   outSig.previousOpen     = lr[1].open;
   outSig.previousClose    = lr[1].close;
   outSig.latestOpen       = lr[0].open;
   outSig.latestClose      = lr[0].close;
   outSig.latestEMA        = ema1;
   outSig.previousEMA      = ema1;
   outSig.crossoverHigh    = lr[0].high;
   outSig.crossoverLow     = lr[0].low;
   outSig.crossoverRange   = rng;
   outSig.crossoverBody    = body;
   outSig.bodyToRangeRatio = body / rng;
   outSig.prevCandleDir    = (lr[1].close > lr[1].open) ? "BULL" : ((lr[1].close < lr[1].open) ? "BEAR" : "DOJI");
   outSig.isNewBar         = true;
   outSig.validData        = true;
   outSig.statusMessage    = bullSweep ? "Pure Liquidity Sell-Side Sweep Reversal" : "Pure Liquidity Buy-Side Sweep Reversal";
   return true;
  }

//+------------------------------------------------------------------+
bool EvaluateLiquidityFilter(const ENUM_SIGNAL_DIRECTION dir, const datetime barTime,
                             const double plannedEntry, const double atrVal, string &outReason)
  {
   outReason = "";
   if(g_prof.liqMode == LIQ_OFF)
      return true;

   if(g_prof.liqMode == LIQ_REQUIRE_SWEEP_IN_LONDON)
     {
      bool inWin = false;
      if(g_prof.enableLiqSwitch)
         inWin = IsInLiquidityRegime(barTime);
      else
        {
         MqlDateTime ldt;
         TimeToStruct(barTime, ldt);
         inWin = (g_prof.sessStartHour <= g_prof.sessEndHour)
                 ? (ldt.hour >= g_prof.sessStartHour && ldt.hour <= g_prof.sessEndHour)
                 : (ldt.hour >= g_prof.sessStartHour || ldt.hour <= g_prof.sessEndHour);
        }
      if(!inWin)
         return true; // Normal session hours pass without sweep gate
     }

   int need = g_prof.liqLookback + g_prof.liqFreshBars + 3;
   MqlRates lr[];
   ArrayResize(lr, need);
   ArraySetAsSeries(lr, true); // [0]=Bar1 completed, [1]=Bar2 completed, ...
   if(CopyRates(_Symbol, g_cfg.timeframe, 1, need, lr) != need)
      return true;

   if(g_prof.liqMode == LIQ_REQUIRE_SWEEP || g_prof.liqMode == LIQ_REQUIRE_SWEEP_IN_LONDON)
     {
      bool swept = false;
      for(int k = 0; k < g_prof.liqFreshBars; k++)
        {
         double swLow = lr[k + 1].low;
         double swHigh = lr[k + 1].high;
         for(int j = k + 2; j <= k + g_prof.liqLookback && j < need; j++)
           {
            if(lr[j].low < swLow)   swLow  = lr[j].low;
            if(lr[j].high > swHigh) swHigh = lr[j].high;
           }
         if(dir == SIGNAL_BUY && lr[k].low < swLow && lr[k].close > swLow)
           { swept = true; break; }
         if(dir == SIGNAL_SELL && lr[k].high > swHigh && lr[k].close < swHigh)
           { swept = true; break; }
        }
      if(!swept)
        {
         outReason = "Liquidity filter: no fresh stop-sweep before signal";
         return false;
        }
      return true;
     }

   if(g_prof.liqMode == LIQ_BLOCK_INTO_POOL && atrVal > 0.0)
     {
      double swHigh = lr[1].high;
      double swLow  = lr[1].low;
      for(int j = 2; j <= g_prof.liqLookback && j < need; j++)
        {
         if(lr[j].high > swHigh) swHigh = lr[j].high;
         if(lr[j].low < swLow)   swLow  = lr[j].low;
        }
      if(dir == SIGNAL_BUY)
        {
         double room = swHigh - plannedEntry;
         if(room >= 0.0 && room < LiquidityPoolMinRoomATR * atrVal)
           {
            outReason = "Liquidity pool: BUY jammed below swing high";
            return false;
           }
        }
      else if(dir == SIGNAL_SELL)
        {
         double room = plannedEntry - swLow;
         if(room >= 0.0 && room < LiquidityPoolMinRoomATR * atrVal)
           {
            outReason = "Liquidity pool: SELL jammed above swing low";
            return false;
           }
        }
     }
   return true;
  }

//+------------------------------------------------------------------+
void ResolveExperimentConfig(void)
  {
   g_cfg.experimentId              = ExperimentID;
   g_cfg.timeframe                 = Timeframe;
   g_cfg.emaPeriod                 = EMAPeriod;
   g_cfg.lotSizePerTrade           = g_rtLotSize;
   g_cfg.tradesPerOpportunity      = TradesPerOpportunity;
   g_cfg.slMode                    = StopLossMode;
   g_cfg.fixedSLPriceDist          = FixedSLPriceDistance;
   g_cfg.riskRewardRatio           = g_rtRiskRewardRatio;
   g_cfg.dynamicBufferPct          = DynamicBufferPercent;
   g_cfg.enableBodyRatio           = EnableBodyRatioFilter;
   g_cfg.minBodyToRangeRatio       = MinBodyToRangeRatio;
   g_cfg.enableNormRangeFilter     = EnableNormRangeFilter;
   g_cfg.minRangeATRMult           = MinRangeATRMultiple;
   g_cfg.maxRangeATRMult           = MaxRangeATRMultiple;
   g_cfg.enableATRPercentileFilter = EnableATRPercentileFilter;
   g_cfg.atrPercentileWindow       = ATRPercentileWindow;
   g_cfg.minATRPercentilePct       = MinATRPercentilePct;
   g_cfg.maxATRPercentilePct       = MaxATRPercentilePct;
   g_cfg.enableMaxSLRiskATR        = EnableMaxSLRiskATRFilter;
   g_cfg.maxSLRiskATRMult          = MaxSLRiskATRMultiple;
   g_cfg.enableEMASlopeFilter      = EnableEMASlopeFilter;
   g_cfg.emaSlopeLookback          = EMASlopeLookbackBars;
   g_cfg.enableM15Filter           = EnableM15EMAFilter;
   g_cfg.enableH1Filter            = EnableH1EMAFilter;
   g_cfg.entrySignalMode           = (int)EntrySignalMode;
   g_cfg.pbTrendBars               = PullbackTrendBars;
   g_cfg.pbTouchATRMult            = PullbackTouchATRMult;
   g_cfg.pbRequireReject           = PullbackRequireReject;
   g_cfg.pullbackMode              = PullbackMode;
   g_cfg.pullbackRetracePct        = PullbackRetracePct;
   g_cfg.pullbackExpiryBars        = PullbackExpiryBars;
   g_cfg.concurrencyMode           = ConcurrencyMode;
   g_cfg.maxSimultaneousGroups     = MaxSimultaneousGroups;
   g_cfg.maxSameDirGroups          = MaxSameDirGroups;
   g_cfg.maxOppositeDirGroups      = MaxOppositeDirGroups;
   g_cfg.enablePortfolioRiskCap    = EnablePortfolioOpenRiskCap;
   g_cfg.maxPortfolioOpenRiskMoney = MaxPortfolioOpenRiskMoney;
   g_cfg.enableMaxSpreadFilter     = EnableMaxSpreadFilter;
   g_cfg.maxAllowedSpreadPoints    = MaxAllowedSpreadPoints;
   g_cfg.commissionPerLotRT        = CommissionPerLotRoundTrip;
   g_cfg.slippagePointsPerSide     = SlippagePointsPerSide;
   g_cfg.simulateSwap              = SimulateOvernightSwap;

   //--- Verbatim Phase 3 preset resolution (1..12; 0 stays Custom)
   ApplyEMA50PresetOverrides(g_rtExperimentPreset, g_cfg);

   //--- Resolve Trading Profile (Custom/Manual, Individual 24h, Exclude London, or Hybrid)
   g_prof.enableSession   = EnableSessionFilter;
   g_prof.invertSession   = InvertSessionFilter;
   g_prof.sessStartHour   = SessionStartHour;
   g_prof.sessEndHour     = SessionEndHour;
   g_prof.liqMode         = LiquidityMode;
   g_prof.liqLookback     = LiquiditySwingLookback;
   g_prof.liqFreshBars    = LiquiditySweepFreshBars;
   g_prof.enableLiqSwitch = EnableLiquidityRegimeSwitch;
   g_prof.liqRegStartHour = LiqRegimeStartHour;
   g_prof.liqRegStartMin  = LiqRegimeStartMin;
   g_prof.liqRegEndHour   = LiqRegimeEndHour;
   g_prof.liqRegEndMin    = LiqRegimeEndMin;
   g_prof.enablePureSweep = EnablePureLiquiditySweepTrades;
   g_prof.liqRegimeRR     = LiquidityRegimeRR;

   if(g_rtTradingProfile == PROFILE_INDIVIDUAL_24H)
     {
      g_prof.enableSession   = false;
      g_prof.invertSession   = false;
      g_prof.liqMode         = LIQ_OFF;
      g_prof.enableLiqSwitch = false;
      g_prof.enablePureSweep = false;
     }
   else if(g_rtTradingProfile == PROFILE_INDIVIDUAL_EXCLUDE_LONDON)
     {
      g_prof.enableSession   = true;
      g_prof.invertSession   = true;
      g_prof.sessStartHour   = 10;
      g_prof.sessEndHour     = 14;
      g_prof.liqMode         = LIQ_OFF;
      g_prof.enableLiqSwitch = false;
      g_prof.enablePureSweep = false;
      if(ExperimentID == "A35-B15-075") g_cfg.experimentId = "P1-NOLON10-14";
     }
   else if(g_rtTradingProfile == PROFILE_HYBRID_LONDON_SWEEP)
     {
      g_prof.enableSession   = false;
      g_prof.invertSession   = false;
      g_prof.liqMode         = LIQ_REQUIRE_SWEEP_IN_LONDON;
      g_prof.liqLookback     = 24;
      g_prof.liqFreshBars    = 6;
      g_prof.enableLiqSwitch = true;
      g_prof.liqRegStartHour = 10;
      g_prof.liqRegStartMin  = 0;
      g_prof.liqRegEndHour   = 15;
      g_prof.liqRegEndMin    = 0;
      g_prof.enablePureSweep = false;
      g_prof.liqRegimeRR     = g_rtUseCustomRR ? g_rtRiskRewardRatio : 1.50;
      if(ExperimentID == "A35-B15-075") g_cfg.experimentId = "P1-HYB-LONSWP";
     }
   else if(g_rtTradingProfile == PROFILE_HYBRID_PURE_SWEEP)
     {
      g_prof.enableSession   = false;
      g_prof.invertSession   = false;
      g_prof.liqMode         = LIQ_OFF;
      g_prof.liqLookback     = 24;
      g_prof.enableLiqSwitch = true;
      g_prof.liqRegStartHour = 10;
      g_prof.liqRegStartMin  = 0;
      g_prof.liqRegEndHour   = 15;
      g_prof.liqRegEndMin    = 0;
      g_prof.enablePureSweep = true;
      g_prof.liqRegimeRR     = g_rtUseCustomRR ? g_rtRiskRewardRatio : 1.50;
      if(ExperimentID == "A35-B15-075") g_cfg.experimentId = "P1-HYB-PURESWP";
     }
   else if(g_rtTradingProfile == PROFILE_LONDON_LIQUIDITY_ONLY)
     {
      g_prof.enableSession   = true;
      g_prof.invertSession   = false; // Trade ONLY inside London 10:00-14:59 EET
      g_prof.sessStartHour   = 10;
      g_prof.sessEndHour     = 14;
      g_prof.liqMode         = LIQ_REQUIRE_SWEEP;
      g_prof.liqLookback     = 24;
      g_prof.liqFreshBars    = 6;
      g_prof.enableLiqSwitch = true;
      g_prof.liqRegStartHour = 10;
      g_prof.liqRegStartMin  = 0;
      g_prof.liqRegEndHour   = 15;
      g_prof.liqRegEndMin    = 0;
      g_prof.enablePureSweep = false;
      g_prof.liqRegimeRR     = g_rtUseCustomRR ? g_rtRiskRewardRatio : 1.50;
      if(ExperimentID == "A35-B15-075") g_cfg.experimentId = "P5-LON-LIQ";
     }

   if(g_rtUseCustomRR && g_rtRiskRewardRatio > 0.0)
      g_cfg.riskRewardRatio = g_rtRiskRewardRatio;
  }

//+------------------------------------------------------------------+
bool ValidateInputs(string &outError)
  {
   outError = "";
   if(MagicNumber <= 0)
     { outError = "MagicNumber must be positive"; return false; }
   if(g_cfg.emaPeriod < 1) { outError = "EMAPeriod must be >= 1"; return false; }
   if(g_cfg.tradesPerOpportunity < 1 || g_cfg.tradesPerOpportunity > P4_MAX_GROUP_TRADES)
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
void SavePersistentState(void)
  {
   if(!g_isTester && g_exec != NULL)
      g_persist.SaveState(*g_exec, g_groups, g_perf, g_portfolioRisk, MagicNumber, g_signal.GetLastEvaluatedBarTime());
  }

//+------------------------------------------------------------------+
void GetStatusPresentation(string &outText, color &outColor)
  {
   if(g_safetyBlocked)
     {
      outText  = "BLOCKED (Safety Lock)";
      outColor = clrOrangeRed;
      return;
     }
   if(ExecutionMode == EXEC_BROKER_ORDERS && !g_recovery.IsReconciled())
     {
      outText  = "BLOCKED (Unreconciled Broker State)";
      outColor = clrOrangeRed;
      return;
     }
   if(ExecutionMode == EXEC_PAPER_TRADING && !EnablePaperTrading)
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
   if(!g_rtEnableTrading)
     {
      outText  = "OFF (New Entries Paused)";
      outColor = clrGold;
      return;
     }
   outText  = (ExecutionMode == EXEC_BROKER_ORDERS) ? "ON (Broker Monitoring)" : "ON (Paper Monitoring)";
   outColor = clrLimeGreen;
  }

//+------------------------------------------------------------------+
string GetEMA50ProfileLabel(const ENUM_EMA50_TRADING_PROFILE prof)
  {
   switch(prof)
     {
      case PROFILE_CUSTOM_MANUAL:             return "0: Custom Manual";
      case PROFILE_INDIVIDUAL_24H:            return "1: Individual 24h Normal";
      case PROFILE_INDIVIDUAL_EXCLUDE_LONDON: return "2: Individual Exclude London (10-14 EET)";
      case PROFILE_HYBRID_LONDON_SWEEP:       return "3: Hybrid London Sweep (1.50 RR)";
      case PROFILE_HYBRID_PURE_SWEEP:         return "4: Hybrid Pure Sweep";
      case PROFILE_LONDON_LIQUIDITY_ONLY:     return "5: London Liquidity Only (10-14 EET)";
     }
   return "Unknown";
  }

//+------------------------------------------------------------------+
void PublishRemoteStatus(void)
  {
   if(!EnableRemoteControlBridge || g_isTester)
      return;

   string statusText = ""; color statusClr = clrWhite;
   GetStatusPresentation(statusText, statusClr);
   SPerformanceStats stats; g_perf.GetStats(stats);
   MqlTick tk; ZeroMemory(tk); SymbolInfoTick(_Symbol, tk);
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT); if(pt <= 0.0) pt = 0.01;

   SRemoteControlStatus st;
   st.eaName              = "EMA50 Primary";
   st.eaKey               = "ema50";
   st.magicNumber         = MagicNumber;
   st.symbol              = _Symbol;
   st.timeframe           = EnumToString(g_cfg.timeframe);
   st.executionMode       = ExecutionModeToString(ExecutionMode);
   st.demoOnlyLocked      = RequireDemoAccountOnly;
   st.allowRealLocked     = !AllowRealAccountExecution;
   st.enableTrading       = g_rtEnableTrading;
   st.eaStatusText        = statusText;
   st.activeProfile       = (int)g_rtTradingProfile;
   st.activeProfileLabel  = GetEMA50ProfileLabel(g_rtTradingProfile);
   st.experimentPreset    = (int)g_rtExperimentPreset;
   st.lotSize             = g_rtLotSize;
   st.useCustomRR         = g_rtUseCustomRR;
   st.effectiveRR         = g_cfg.riskRewardRatio;
   st.minAllowedLot       = RemoteMinLotSize;
   st.maxAllowedLot       = RemoteMaxLotSize;
   st.accountBalance      = AccountInfoDouble(ACCOUNT_BALANCE);
   st.accountEquity       = AccountInfoDouble(ACCOUNT_EQUITY);
   st.freeMargin          = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   st.floatingPL          = (g_exec != NULL) ? g_exec.GetTotalFloatingPL() : 0.0;
   st.realizedNetPL       = stats.totalRealizedNetPL;
   st.maxDrawdownMoney    = stats.maxDrawdownMoney;
   st.openPositions       = (g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0;
   st.pendingGroups       = g_groups.GetPendingGroupCount();
   st.winningOpps         = stats.winningOpportunities;
   st.losingOpps          = stats.losingOpportunities;
   st.lossStreak          = g_groups.GetConsecutiveLosingGroups();
   st.maxLossStreak       = g_groups.GetMaxConsecutiveLosingGroups();
   st.stoppedByLossLimit  = g_groups.IsStoppedByLossLimit();
   st.lastRejectReason    = stats.lastRejectionReason;
   st.serverTimeStr       = TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS);
   st.currentBid          = tk.bid;
   st.currentAsk          = tk.ask;
   st.spreadPoints        = (tk.bid > 0.0 && tk.ask >= tk.bid) ? ((tk.ask - tk.bid) / pt) : 0.0;

   g_ctrlBridge.PublishStatus(st);
   g_lastStatusPublish = TimeLocal();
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
   SExecutionSummary execStats;
   g_perf.GetExecutionSummary(execStats);

   string emaText = (g_lastDisplayedEMA > 0.0) ? DoubleToString(g_lastDisplayedEMA, _Digits) : "Waiting...";
   int openPos    = (g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0;
   double floatPL = (g_exec != NULL) ? g_exec.GetTotalFloatingPL() : 0.0;
   string recText = (ExecutionMode == EXEC_BROKER_ORDERS)
                    ? (g_recovery.IsReconciled() ? "RECONCILED" : "PENDING")
                    : "PAPER-SIM";

   g_dashboard.UpdatePhase5(statusText,
                            statusClr,
                            "EMA 50 (Bar1):",
                            emaText,
                            stats,
                            execStats,
                            openPos,
                            g_groups.GetPendingGroupCount(),
                            g_groups.GetConsecutiveLosingGroups(),
                            g_groups.GetMaxConsecutiveLosingGroups(),
                            floatPL,
                            recText);
  }

//+------------------------------------------------------------------+
void OnManagedTradeClosed(const SManagedTrade &closedTrade)
  {
   g_perf.RecordTradeClosed(closedTrade);
   g_csv.LogClosedTrade(closedTrade);
   g_csv.LogEvent("TRADE_CLOSED",
                  closedTrade.groupId,
                  "TradeID=" + IntegerToString(closedTrade.tradeId) +
                  " PosID=" + IntegerToString((long)closedTrade.brokerPositionId) +
                  " Reason=" + closedTrade.closeReason +
                  " ClosePrice=" + DoubleToString(closedTrade.closePrice, _Digits) +
                  " Swap=" + DoubleToString(closedTrade.swap, 2) +
                  " Comm=" + DoubleToString(closedTrade.commission, 2) +
                  " NetPL=" + DoubleToString(closedTrade.netPL, 2));

   SOpportunityGroup finalizedGroup;
   bool didFinalize   = false;
   bool triggeredStop = false;
   g_groups.OnTradeClosed(closedTrade, finalizedGroup, didFinalize, triggeredStop);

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
         Print("[XAUUSD_EMA50_Phase5EA] ", stopMsg);
         g_csv.LogEvent("LOSS_LIMIT_STOP", finalizedGroup.opportunityId, stopMsg);
         g_notify.SendAlert("HALT_3LOSS", stopMsg, true);
        }
      else
        {
         g_notify.SendAlert("GROUP_CLOSE",
                            GroupResultToString(finalizedGroup.resultClass) +
                            " G#" + IntegerToString(finalizedGroup.opportunityId) +
                            " Net=$" + DoubleToString(finalizedGroup.actualGroupNetPL, 2) +
                            " Streak=" + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                            "/" + IntegerToString(g_groups.GetMaxConsecutiveLosingGroups()));
        }
      PublishRemoteStatus();

      if(ExecutionMode == EXEC_PAPER_TRADING && EnableSLReverseExperiment &&
         finalizedGroup.resultClass == GROUP_LOSS && !IsSAROpportunity(finalizedGroup.opportunityId) &&
         !g_groups.IsStoppedByLossLimit() && g_rtEnableTrading && EnablePaperTrading)
        {
         double parentDist = 0.0;
         if(finalizedGroup.entryPrices[0] > 0.0 && finalizedGroup.stopLoss > 0.0)
            parentDist = MathAbs(finalizedGroup.entryPrices[0] - finalizedGroup.stopLoss);
         g_pendingSAR.active      = true;
         g_pendingSAR.direction   = (finalizedGroup.direction == SIGNAL_BUY) ? SIGNAL_SELL : SIGNAL_BUY;
         g_pendingSAR.riskDist    = parentDist;
         g_pendingSAR.atr14       = finalizedGroup.atr14;
         g_pendingSAR.parentOppId = finalizedGroup.opportunityId;
        }
     }
  }

//+------------------------------------------------------------------+
void ExecutePendingSAR(const MqlTick &tick)
  {
   if(!g_pendingSAR.active || ExecutionMode != EXEC_PAPER_TRADING || !EnableSLReverseExperiment)
     {
      ResetPendingSAR();
      return;
     }

   ENUM_SIGNAL_DIRECTION dir = g_pendingSAR.direction;
   double dist = g_pendingSAR.riskDist;
   if(SLReverseSLATRMult > 0.0 && g_pendingSAR.atr14 > 0.0)
      dist = g_pendingSAR.atr14 * SLReverseSLATRMult;
   long parentId = g_pendingSAR.parentOppId;
   ResetPendingSAR();

   if(dist <= 0.0 || g_groups.IsStoppedByLossLimit() || !g_rtEnableTrading || !EnablePaperTrading)
      return;

   double rawQuote = (dir == SIGNAL_BUY) ? tick.ask : tick.bid;
   double entry    = g_riskMgr.ApplyEntrySlippage(dir, rawQuote);
   double sl       = P4NormalizePriceToTick(_Symbol, (dir == SIGNAL_BUY) ? (entry - dist) : (entry + dist));
   double riskDist = MathAbs(entry - sl);
   double tp       = P4NormalizePriceToTick(_Symbol, (dir == SIGNAL_BUY) ? (entry + riskDist * SLReverseRR) : (entry - riskDist * SLReverseRR));
   if(sl <= 0.0 || tp <= 0.0 || riskDist <= 0.0)
      return;

   long oppId = g_groups.AllocateOpportunityId();
   RegisterSAROpportunity(oppId);
   g_perf.RecordSignalSeen(dir, tick.time);

   int n = g_cfg.tradesPerOpportunity;
   double lots[], entries[], tps[]; string cmts[];
   ArrayResize(lots, n); ArrayResize(entries, n); ArrayResize(tps, n); ArrayResize(cmts, n);
   for(int i = 0; i < n; i++)
     {
      entries[i] = P4NormalizePriceToTick(_Symbol, entry);
      tps[i]     = tp;
      cmts[i]    = BuildGroupOrderComment("G", oppId, i);
     }

   SGroupRiskCheck rc;
   if(!g_riskMgr.EvaluateOpportunityRisk(dir, g_cfg.lotSizePerTrade, n, entries, sl,
                                         g_groups.GetConsecutiveLosingGroups(),
                                         g_groups.IsStoppedByLossLimit(), false, rc))
      return;
   for(int i = 0; i < n; i++) lots[i] = rc.normalizedLotPerTrade;

   SPerformanceStats st; g_perf.GetStats(st);
   SPortfolioCheckResult pr;
   if(!g_portfolioRisk.EvaluatePortfolioEntry(dir, rc.totalGroupRiskMoney, g_groups, *g_exec, g_riskMgr,
                                              _Symbol, MagicNumber, st.totalRealizedNetPL,
                                              g_exec.GetTotalFloatingPL(), st.maxDrawdownMoney, pr))
      return;

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double spr = (pt > 0.0) ? ((tick.ask - tick.bid) / pt) : 0.0;
   SExecutionGroupResult execRes; long ids[]; string err = "";
   if(!g_exec.OpenGroup(oppId, dir, n, lots, entries, sl, tps, tick.time, spr, cmts, execRes, ids, err))
      return;

   SOpportunityGroup grp;
   ResetOpportunityGroup(grp);
   grp.opportunityId             = oppId;
   grp.magicNumber               = MagicNumber;
   grp.executionMode             = ExecutionMode;
   grp.direction                 = dir;
   grp.signalCandleTime          = tick.time;
   grp.entryTime                 = tick.time;
   grp.emaValue                  = g_lastDisplayedEMA;
   grp.stopLoss                  = sl;
   grp.expectedTradeCount        = (execRes.filledCount > 0) ? execRes.filledCount : n;
   grp.plannedGroupRisk          = rc.totalGroupRiskMoney;
   grp.portfolioOpenRiskAtEntry  = pr.projectedOpenRiskMoney;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   grp.rejectionReason           = "SAR_AT_SL_FROM_" + IntegerToString(parentId);
   for(int i = 0; i < n && i < P4_MAX_GROUP_TRADES; i++)
     {
      if(execRes.fills[i].success)
        {
         grp.tradeIds[i]    = execRes.fills[i].tradeId;
         grp.entryPrices[i] = execRes.fills[i].fillPrice;
         grp.takeProfits[i] = execRes.fills[i].takeProfit;
         grp.lotSizes[i]    = execRes.fills[i].filledLot;
        }
     }
   g_groups.RegisterActiveGroup(grp);
   g_perf.RecordOpportunityAccepted();
   g_csv.LogEvent("SAR_AT_SL", oppId, "Parent=" + IntegerToString(parentId) + " Dir=" + SignalDirectionToString(dir));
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
   ResetOpportunityGroup(rej);
   rej.opportunityId             = oppId;
   rej.magicNumber               = MagicNumber;
   rej.executionMode             = ExecutionMode;
   rej.direction                 = sig.direction;
   rej.signalCandleTime          = sig.signalCandleTime;
   rej.entryTime                 = 0;
   rej.pullbackUsed              = pullbackUsed;
   rej.pullbackBarsWaited        = pullbackBarsWaited;
   rej.emaValue                  = sig.latestEMA;
   rej.previousEMA               = sig.previousEMA;
   rej.previousClose             = sig.previousClose;
   rej.latestClose               = sig.latestClose;
   rej.crossoverHigh             = sig.crossoverHigh;
   rej.crossoverLow              = sig.crossoverLow;
   rej.crossoverBody             = sig.crossoverBody;
   rej.bodyToRangeRatio          = candleDiag.bodyToRangeRatio;
   rej.rangeToATRRatio           = candleDiag.rangeToATRRatio;
   rej.prevCandleDir             = sig.prevCandleDir;
   rej.atr14                     = volDiag.atrValue;
   rej.atrRelRatio               = volDiag.atrRelativeRatio;
   rej.entryToEMA_ATR            = volDiag.entryToEMA_ATR;
   rej.emaSlopeN                 = trendDiag.emaSlopeN;
   rej.m15Close                  = trendDiag.m15Close;
   rej.m15EMA50                  = trendDiag.m15EMA50;
   rej.h1Close                   = trendDiag.h1Close;
   rej.h1EMA50                   = trendDiag.h1EMA50;
   rej.dynamicBuffer             = dynamicBuffer;
   rej.stopLoss                  = stopLoss;
   rej.expectedTradeCount        = 0;
   rej.plannedGroupRisk          = plannedRisk;
   rej.portfolioOpenRiskAtEntry  = portfolioOpenRisk;
   rej.resultClass               = GROUP_REJECTED;
   rej.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   rej.rejectionReason           = reason;

   g_csv.LogOpportunity(rej);
   g_csv.LogEvent("OPPORTUNITY_REJECTED", oppId, SignalDirectionToString(sig.direction) + " | " + reason);
   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalCandleTime,
                                sig.crossoverLow, sig.crossoverHigh, stopLoss, 0.0, false, reason);

   SavePersistentState();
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
void ProcessOpenPositions(const MqlTick &tick)
  {
   if(g_exec == NULL)
      return;

   SManagedTrade closedTrades[];
   g_exec.ProcessTick(tick, g_riskMgr, closedTrades);

   int closedCount = ArraySize(closedTrades);
   if(closedCount > 0)
     {
      for(int i = 0; i < closedCount; i++)
         OnManagedTradeClosed(closedTrades[i]);

      SavePersistentState();
     }

   if(closedCount > 0 || g_exec.GetOpenTradeCount() > 0)
      g_perf.UpdateEquityDrawdown(g_exec.GetTotalFloatingPL());
  }

//+------------------------------------------------------------------+
bool ComputeTradeLevels(const SCrossoverSignal &sig,
                        const double entryPrice,
                        STradeLevels &outLevels)
  {
   double effRR = IsInLiquidityRegime(sig.signalCandleTime) ? g_prof.liqRegimeRR : g_cfg.riskRewardRatio;
   if(g_cfg.slMode == SL_FIXED_PRICE_DISTANCE)
      return BuildAndValidateFixedPriceLevels(_Symbol, sig.direction, entryPrice,
                                              g_cfg.fixedSLPriceDist, effRR, outLevels);

   return BuildAndValidateTradeLevels(_Symbol, sig.direction, entryPrice,
                                      sig.crossoverHigh, sig.crossoverLow,
                                      g_cfg.dynamicBufferPct, effRR, outLevels);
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

   double rawQuote = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double entryPrice = (ExecutionMode == EXEC_PAPER_TRADING)
                       ? g_riskMgr.ApplyEntrySlippage(sig.direction, rawQuote)
                       : P4NormalizePriceToTick(_Symbol, rawQuote);

   int n = g_cfg.tradesPerOpportunity;
   double lots[];
   double entryPrices[];
   double takeProfits[];
   string comments[];
   ArrayResize(lots, n);
   ArrayResize(entryPrices, n);
   ArrayResize(takeProfits, n);
   ArrayResize(comments, n);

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
      entryPrices[i] = P4NormalizePriceToTick(_Symbol, entryPrice);
      takeProfits[i] = firstLevels.takeProfit;
      comments[i]    = BuildGroupOrderComment("G", oppId, i);
     }

   //--- Evaluate group risk & loss-streak circuit breaker (volume limit checked in broker mode)
   SGroupRiskCheck riskCheck;
   bool enforceVolLimit = (ExecutionMode == EXEC_BROKER_ORDERS);
   if(!g_riskMgr.EvaluateOpportunityRisk(sig.direction, g_cfg.lotSizePerTrade, n,
                                         entryPrices, firstLevels.stopLoss,
                                         g_groups.GetConsecutiveLosingGroups(),
                                         g_groups.IsStoppedByLossLimit(), enforceVolLimit, riskCheck))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, signalVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, 0.0,
                        pullbackUsed, pullbackBarsWaited, riskCheck.rejectReason);
      return;
     }

   for(int i = 0; i < n; i++)
      lots[i] = riskCheck.normalizedLotPerTrade;

   //--- Evaluate PortfolioRiskManager (slots, candle risk, strategy cap, shared cross-EA cap, daily loss, DD)
   SPortfolioCheckResult portRes;
   if(!g_portfolioRisk.EvaluatePortfolioEntry(sig.direction, riskCheck.totalGroupRiskMoney,
                                              g_groups, *g_exec, g_riskMgr, _Symbol, MagicNumber,
                                              st.totalRealizedNetPL, g_exec.GetTotalFloatingPL(),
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

   //--- Final broker preflight right before invoking execution engine
   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      if(!g_recovery.IsReconciled())
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, entryVolDiag,
                           firstLevels.dynamicBuffer, firstLevels.stopLoss,
                           riskCheck.totalGroupRiskMoney, portRes.currentOpenRiskMoney,
                           pullbackUsed, pullbackBarsWaited,
                           "Blocked: broker positions not yet reconciled");
         return;
        }
     }

   double spreadPoints = 0.0;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point > 0.0) spreadPoints = (tick.ask - tick.bid) / point;

   datetime entryTime = (tick.time > 0) ? tick.time : TimeCurrent();
   SExecutionGroupResult execRes;
   long createdIds[];
   string engineErr = "";

   g_exec.SetSignalTimestampUs(GetMicrosecondCount());
   bool ok = g_exec.OpenGroup(oppId, sig.direction, n, lots, entryPrices, firstLevels.stopLoss,
                              takeProfits, entryTime, spreadPoints, comments, execRes, createdIds, engineErr);

   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      for(int fi = 0; fi < execRes.requestedCount; fi++)
        {
         if(execRes.fills[fi].requestedLot > 0.0 || execRes.fills[fi].errorMessage != "" || execRes.fills[fi].success)
           {
            g_perf.RecordExecutionFill(execRes.fills[fi], entryTime);
            g_csv.LogExecutionQuality(MagicNumber, oppId, sig.direction,
                                      sig.signalCandleTime, entryTime, execRes.fills[fi]);
           }
        }
     }

   //--- Clean full rejection (0 fills placed)
   if(!ok && execRes.filledCount == 0)
     {
      if(execRes.uncertainState)
         g_recovery.MarkUnreconciled();

      RejectOpportunity(oppId, sig, candleDiag, trendDiag, entryVolDiag,
                        firstLevels.dynamicBuffer, firstLevels.stopLoss,
                        riskCheck.totalGroupRiskMoney, portRes.currentOpenRiskMoney,
                        pullbackUsed, pullbackBarsWaited, engineErr);
      return;
     }

   //--- Full success OR partial broker group fill (safely manage every filled position!)
   int actualCount = execRes.filledCount;
   if(actualCount <= 0)
      actualCount = n;

   SOpportunityGroup grp;
   ResetOpportunityGroup(grp);
   grp.opportunityId             = oppId;
   grp.magicNumber               = MagicNumber;
   grp.executionMode             = ExecutionMode;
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
   grp.expectedTradeCount        = actualCount;
   grp.partialFillDetected       = execRes.partialExecution || !ok;
   grp.plannedGroupRisk          = riskCheck.totalGroupRiskMoney;
   grp.portfolioOpenRiskAtEntry  = portRes.projectedOpenRiskMoney;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   grp.rejectionReason           = (!ok) ? ("PARTIAL_EXECUTION: " + engineErr) : "";

   int fillSlot = 0;
   for(int i = 0; i < n && fillSlot < P4_MAX_GROUP_TRADES; i++)
     {
      if(execRes.fills[i].success)
        {
         grp.tradeIds[fillSlot]           = execRes.fills[i].tradeId;
         grp.brokerPositionIds[fillSlot]  = execRes.fills[i].positionId;
         grp.brokerOrderTickets[fillSlot] = execRes.fills[i].orderTicket;
         grp.entryPrices[fillSlot]        = execRes.fills[i].fillPrice;
         grp.takeProfits[fillSlot]        = execRes.fills[i].takeProfit;
         grp.lotSizes[fillSlot]           = execRes.fills[i].filledLot;
         fillSlot++;
        }
     }

   g_groups.RegisterActiveGroup(grp);
   g_perf.RecordOpportunityAccepted();

   if(grp.partialFillDetected)
     {
      if(execRes.uncertainState)
         g_recovery.MarkUnreconciled();

      g_csv.LogEvent("PARTIAL_GROUP_EXECUTION", oppId,
                     "Filled " + IntegerToString(actualCount) + "/" + IntegerToString(n) +
                     " trades | " + engineErr);
     }
   else
     {
      g_csv.LogEvent("GROUP_OPENED", oppId,
                     ExecutionModeToString(ExecutionMode) + " " +
                     SignalDirectionToString(sig.direction) +
                     " Trades=" + IntegerToString(actualCount) +
                     " Entry=" + DoubleToString(grp.entryPrices[0], _Digits) +
                     " SL=" + DoubleToString(firstLevels.stopLoss, _Digits) +
                     " TP=" + DoubleToString(grp.takeProfits[0], _Digits) +
                     " Risk=$" + DoubleToString(riskCheck.totalGroupRiskMoney, 2));
     }

   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalCandleTime,
                                sig.crossoverLow, sig.crossoverHigh,
                                firstLevels.stopLoss, grp.takeProfits[0], true, "");

   g_notify.SendAlert("OPEN",
                      SignalDirectionToString(sig.direction) + " " + IntegerToString(actualCount) +
                      "x" + DoubleToString(grp.lotSizes[0], 2) +
                      " @ " + DoubleToString(grp.entryPrices[0], _Digits) +
                      " SL=" + DoubleToString(firstLevels.stopLoss, _Digits) +
                      " TP=" + DoubleToString(grp.takeProfits[0], _Digits));
   SavePersistentState();
   PublishRemoteStatus();
  }

//+------------------------------------------------------------------+
void HandleCrossoverSignal(const SCrossoverSignal &sig, const MqlTick &tick)
  {
   if(g_pullback.HasPending())
      CancelPendingPullbackLogged("Pullback superseded by newer crossover signal");

   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalCandleTime);

   SCandleQualityDiagnostics candleDiag;
   candleDiag.passed = false; candleDiag.bodyToRangeRatio = sig.bodyToRangeRatio;
   candleDiag.rangeToATRRatio = 0.0; candleDiag.rejectReason = "";

   STrendDiagnostics trendDiag;
   trendDiag.passed = false; trendDiag.emaSlopeN = 0.0;
   trendDiag.m15Close = 0.0; trendDiag.m15EMA50 = 0.0;
   trendDiag.h1Close = 0.0; trendDiag.h1EMA50 = 0.0; trendDiag.rejectReason = "";

   SVolatilityDiagnostics volDiag;
   volDiag.passed = false; volDiag.atrReady = false; volDiag.atrValue = 0.0;
   volDiag.atrRelativeRatio = 0.0; volDiag.atrPercentilePct = 0.0;
   volDiag.entryToEMADist = 0.0; volDiag.entryToEMA_ATR = 0.0;
   volDiag.slDistToEMA_ATR = 0.0; volDiag.rejectReason = "";

   double plannedEntry = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;

   //--- 1. Runtime account safety check in broker mode (re-verified live)
   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult safety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, safety, RequireDemoAccountOnly))
        {
         g_safetyBlocked  = true;
         g_safetyBlockMsg = safety.rejectReason;
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                           "[SafetyLock] " + safety.rejectReason);
         return;
        }
      g_safetyBlocked  = false;
      g_safetyBlockMsg = "";
     }

   //--- 2. Master switches
   if(ExecutionMode == EXEC_PAPER_TRADING && !EnablePaperTrading)
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "Paper trading disabled (EnablePaperTrading=false)");
      return;
     }

   if(!g_rtEnableTrading)
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "New entries paused (EnableTrading=false)");
      return;
     }

   //--- 3. Circuit breaker check
   if(g_groups.IsStoppedByLossLimit())
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                        "Stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                        " consecutive losing groups");
      return;
     }

   //--- 4. Optional session & spread filters
   if(g_prof.enableSession)
     {
      MqlDateTime sdt;
      TimeToStruct(sig.signalCandleTime, sdt);
      bool inSession = (g_prof.sessStartHour <= g_prof.sessEndHour)
                       ? (sdt.hour >= g_prof.sessStartHour && sdt.hour <= g_prof.sessEndHour)
                       : (sdt.hour >= g_prof.sessStartHour || sdt.hour <= g_prof.sessEndHour);
      bool allowed = g_prof.invertSession ? !inSession : inSession;
      if(!allowed)
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag, 0.0, 0.0, 0.0, 0.0, false, 0,
                           (g_prof.invertSession ? "Excluded session window (Hour=" : "Outside session window (Hour=") +
                           IntegerToString(sdt.hour) + ")");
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

   //--- 5. SL / TP levels validation
   STradeLevels baseLvls;
   if(!ComputeTradeLevels(sig, plannedEntry, baseLvls))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, baseLvls.rejectReason);
      return;
     }

   //--- 6. Volatility & ATR diagnostics
   if(!g_volFilter.Evaluate(sig, plannedEntry, baseLvls.stopLoss, volDiag))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, volDiag.rejectReason);
      return;
     }

   //--- 7. Candle quality filter (bypassed if signal is standalone Pure Liquidity Sweep)
   bool isPureLiqRegimeSignal = (g_prof.enableLiqSwitch && g_prof.enablePureSweep &&
                                 IsInLiquidityRegime(sig.signalCandleTime));
   if(!isPureLiqRegimeSignal)
     {
      if(!g_candleFilter.Evaluate(sig, volDiag.atrValue, volDiag.atrReady, candleDiag))
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                           baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, candleDiag.rejectReason);
         return;
        }
     }
   else
     {
      candleDiag.passed = true;
     }

   if(EnableRejectionWickFilter && sig.crossoverRange > 1e-12)
     {
      double rejWick = (sig.direction == SIGNAL_BUY)
                       ? (MathMin(sig.latestOpen, sig.latestClose) - sig.crossoverLow)
                       : (sig.crossoverHigh - MathMax(sig.latestOpen, sig.latestClose));
      double wickRatio = rejWick / sig.crossoverRange;
      if(wickRatio < MinRejectionWickRatio)
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                           baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0,
                           "RejectionWick (" + DoubleToString(wickRatio, 2) + ") < " + DoubleToString(MinRejectionWickRatio, 2));
         return;
        }
     }

   //--- 7b. Optional Liquidity Sweep / Pool filter
   if(!isPureLiqRegimeSignal)
     {
      string liqReason = "";
      if(!EvaluateLiquidityFilter(sig.direction, sig.signalCandleTime, plannedEntry, volDiag.atrValue, liqReason))
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                           baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, liqReason);
         return;
        }
     }

   //--- 8. Trend filter (bypassed during counter-move Pure Liquidity Sweep regime)
   if(!isPureLiqRegimeSignal)
     {
      if(!g_trendFilter.Evaluate(g_ema, sig.direction, trendDiag))
        {
         RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                           baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, trendDiag.rejectReason);
         return;
        }
     }
   else
     {
      trendDiag.passed = true;
     }

   //--- 9. Concurrency slot check before queueing pullback
   string slotErr = "";
   if(!g_portfolioRisk.CanOpenDirectionSlot(sig.direction, g_groups, slotErr))
     {
      RejectOpportunity(oppId, sig, candleDiag, trendDiag, volDiag,
                        baseLvls.dynamicBuffer, baseLvls.stopLoss, 0.0, 0.0, false, 0, slotErr);
      return;
     }

   //--- 10. Pullback confirmation or immediate entry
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
//+------------------------------------------------------------------+
void ProcessRemoteControlCommands(void)
  {
   if(!EnableRemoteControlBridge || g_isTester)
      return;

   SRemoteControlCommand cmd; bool hasNew = false; string clampNotes = "";
   if(!g_ctrlBridge.PollCommand(cmd, hasNew, clampNotes) || !hasNew)
      return;

   g_rtEnableTrading    = cmd.enableTrading;
   g_rtTradingProfile   = (ENUM_EMA50_TRADING_PROFILE)cmd.profileOrPreset;
   g_rtExperimentPreset = (ENUM_P3_EXPERIMENT_PRESET)cmd.experimentPreset;
   g_rtLotSize          = cmd.lotSize;
   g_rtUseCustomRR      = cmd.useCustomRR;
   g_rtRiskRewardRatio  = cmd.riskRewardRatio;

   ResolveExperimentConfig();

   string resMsg = "Applied #" + IntegerToString(cmd.commandSeq) + " from " + cmd.sourceClient +
                   ": Trading=" + (g_rtEnableTrading ? "ON" : "OFF") +
                   " Profile=" + IntegerToString((int)g_rtTradingProfile) +
                   " Lot=" + DoubleToString(g_rtLotSize, 2) +
                   " RR=" + (g_rtUseCustomRR ? DoubleToString(g_rtRiskRewardRatio, 2) : "Preset");
   if(clampNotes != "")
      resMsg += " [" + clampNotes + "]";

   if(cmd.resetLossStop && (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
     {
      g_groups.ManualResetStopState();
      g_csv.LogEvent("REMOTE_LOSS_RESET", 0, "Circuit breaker reset via " + cmd.sourceClient);
      resMsg += " + LossReset";
     }

   if(cmd.emergencyCloseAll && g_exec != NULL && g_exec.GetOpenTradeCount() > 0)
     {
      SManagedTrade closed[]; string cerr = "";
      g_exec.CloseAllOpenTrades("REMOTE_EMERGENCY_CLOSE", g_riskMgr, closed, cerr);
      for(int i = 0; i < ArraySize(closed); i++)
         OnManagedTradeClosed(closed[i]);
      g_notify.SendAlert("EMERGENCY_CLOSE", "Closed " + IntegerToString(ArraySize(closed)) + " open positions via " + cmd.sourceClient, true);
      resMsg += " + EmergencyClose(" + IntegerToString(ArraySize(closed)) + ")";
     }

   g_ctrlBridge.AcknowledgeCommand(cmd.commandSeq, resMsg);
   g_csv.LogEvent("REMOTE_CONTROL_CMD", 0, resMsg);
   g_notify.SendAlert("CONTROL", resMsg);
   SavePersistentState();
   RefreshDashboard();
   PublishRemoteStatus();
  }

//+------------------------------------------------------------------+
int OnInit(void)
  {
   g_isTester       = (bool)MQLInfoInteger(MQL_TESTER);
   g_isVisualTester = (bool)MQLInfoInteger(MQL_VISUAL_MODE);
   g_safetyBlocked  = false;
   g_safetyBlockMsg = "";
   ResetPendingSAR();
   ArrayResize(g_sarOppIds, 0);

   g_rtEnableTrading    = EnableTrading;
   g_rtTradingProfile   = TradingProfile;
   g_rtExperimentPreset = ExperimentPreset;
   g_rtLotSize          = LotSizePerTrade;
   g_rtUseCustomRR      = UseCustomManualRR;
   g_rtRiskRewardRatio  = RiskRewardRatio;

   ResolveExperimentConfig();

   string inputErr = "";
   if(!ValidateInputs(inputErr))
     {
      Print("[XAUUSD_EMA50_Phase4EA] Input error: ", inputErr);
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

   double effComm = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : g_cfg.commissionPerLotRT;
   double effSlip = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : g_cfg.slippagePointsPerSide;
   bool   effSwap = (ExecutionMode == EXEC_BROKER_ORDERS) ? false : g_cfg.simulateSwap;

   g_riskMgr.Init(_Symbol, EnableMaximumGroupRisk, MaximumGroupRiskMoney,
                  MaximumConsecutiveLosingGroups, effComm, effSlip, effSwap);

   g_portfolioRisk.Init(g_cfg.concurrencyMode, g_cfg.maxSimultaneousGroups,
                        g_cfg.maxSameDirGroups, g_cfg.maxOppositeDirGroups,
                        g_cfg.enablePortfolioRiskCap, g_cfg.maxPortfolioOpenRiskMoney,
                        EnableMaxCandleRisk, MaxCandleRiskMoney,
                        EnableMaxDailyLoss, MaxDailyLossMoney,
                        EnableMaxAccountDrawdown, MaxAccountDrawdownMoney,
                        EnableSharedCrossEARiskCap, MaxSharedAccountOpenRiskMoney);

   g_paperEngine.Init(_Symbol, MagicNumber, g_cfg.commissionPerLotRT, 1);
   g_brokerEngine.Init(_Symbol, MagicNumber, AllowRealAccountExecution,
                       BrokerDeviationPoints, MaxOrderRetryAttempts, 100,
                       MinFreeMarginReserveMoney, MinFreeMarginReservePct, 1, RequireDemoAccountOnly);

   //--- Strict dual-mode routing
   if(ExecutionMode == EXEC_BROKER_ORDERS)
      g_exec = GetPointer(g_brokerEngine);
   else
      g_exec = GetPointer(g_paperEngine);

   g_groups.Init(MaximumConsecutiveLosingGroups, 1, 0, false);
   g_perf.Reset();
   g_signal.Init(_Symbol, g_cfg.timeframe, 0, (ENUM_ENTRY_SIGNAL_MODE)g_cfg.entrySignalMode,
                 g_cfg.pbTrendBars, g_cfg.pbTouchATRMult, g_cfg.pbRequireReject);

   g_txMgr.Init(_Symbol, MagicNumber);
   g_recovery.Init(_Symbol, MagicNumber);

   g_csv.Init("EMA50", _Symbol, g_cfg.timeframe, MagicNumber, g_cfg.experimentId, g_isTester, "XAUUSD_Phase5");
   g_persist.Init(g_csv.GetFolder());

   //--- Safety check upfront in Broker Mode (never fails init abruptly; engages Safety Lock!)
   long acctTradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult initSafety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, initSafety, RequireDemoAccountOnly))
        {
         g_safetyBlocked  = true;
         g_safetyBlockMsg = initSafety.rejectReason;
         Print("[XAUUSD_EMA50_Phase5EA][SAFETY BLOCK] ", g_safetyBlockMsg);
         g_csv.LogEvent("SAFETY_BLOCK_INIT", 0, g_safetyBlockMsg);
        }
     }

   if(!g_isTester)
     {
      datetime restoredBarTime = 0;
      if(g_persist.LoadState(*g_exec, g_groups, g_perf, g_portfolioRisk, restoredBarTime))
         g_signal.SetLastEvaluatedBarTime(restoredBarTime);

      if(ResetConsecutiveLossStop && UninitializeReason() != REASON_CHARTCHANGE &&
         (g_groups.IsStoppedByLossLimit() || g_groups.GetConsecutiveLosingGroups() > 0))
        {
         g_groups.ManualResetStopState();
         g_csv.LogEvent("MANUAL_RESET", 0, "Manual reset of consecutive loss stop");
        }
     }

   //--- Reconcile broker PositionsTotal() & HistoryDealsTotal() against loaded state
   SManagedTrade offlineClosed[];
   SOpportunityGroup offlineFinalized[];
   bool recoveryStop = false;
   SRecoverySummary recSummary;
   if(g_recovery.ReconcileStartup(*g_exec, g_groups, offlineClosed, offlineFinalized, recoveryStop, recSummary))
     {
      for(int i = 0; i < ArraySize(offlineClosed); i++)
        {
         g_perf.RecordTradeClosed(offlineClosed[i]);
         g_csv.LogClosedTrade(offlineClosed[i]);
         g_csv.LogEvent("RECOVERY_TRADE_CLOSED", offlineClosed[i].groupId,
                        "PosID=" + IntegerToString((long)offlineClosed[i].brokerPositionId) +
                        " NetPL=" + DoubleToString(offlineClosed[i].netPL, 2));
        }
      for(int i = 0; i < ArraySize(offlineFinalized); i++)
        {
         g_perf.RecordGroupFinalized(offlineFinalized[i]);
         g_csv.LogOpportunity(offlineFinalized[i]);
         g_csv.LogEvent("RECOVERY_GROUP_CLOSED", offlineFinalized[i].opportunityId,
                        "Result=" + GroupResultToString(offlineFinalized[i].resultClass) +
                        " NetPL=" + DoubleToString(offlineFinalized[i].actualGroupNetPL, 2));
        }
      if(recoveryStop)
         g_csv.LogEvent("LOSS_LIMIT_STOP", 0, "Triggered during offline startup reconciliation");

      g_csv.LogEvent("RECOVERY_COMPLETE", 0, recSummary.statusMessage);
     }
   else
     {
      g_csv.LogEvent("RECOVERY_FAILED", 0, recSummary.statusMessage);
      Print("[XAUUSD_EMA50_Phase4EA][RECOVERY FAILED] ", recSummary.statusMessage);
     }

   SavePersistentState();

   g_dashboard.Init(ChartID(), _Symbol, g_cfg.timeframe,
                    "XAUUSD EMA50 PHASE 5", g_cfg.experimentId,
                    ExecutionMode, acctTradeMode, MagicNumber,
                    (!g_isTester || g_isVisualTester));
   g_ctrlBridge.Init(_Symbol, MagicNumber, "ema50", RemoteMinLotSize, RemoteMaxLotSize, 5, 12, 0.25, 5.00);
   g_notify.Init("EMA50", MagicNumber, EnablePushNotifications, g_isTester, 2);
   if(!g_isTester && EnableRemoteControlBridge)
      EventSetTimer(MathMax(1, RemoteControlPollSeconds));
   if(g_safetyBlocked)
      g_notify.SendAlert("SAFETY_BLOCK", g_safetyBlockMsg, true);
   else
      g_notify.SendAlert("INIT", "Started " + ExecutionModeToString(ExecutionMode) + " | Trading=" + (g_rtEnableTrading ? "ON" : "OFF"));
   g_csv.LogEvent("INIT", 0,
                  "Phase 5 EMA50 EA initialized | Mode=" + ExecutionModeToString(ExecutionMode) +
                  " DemoOnly=" + (RequireDemoAccountOnly ? "1" : "0") +
                  " Preset=" + IntegerToString((int)g_rtExperimentPreset) +
                  " Exp=" + g_cfg.experimentId +
                  " Magic=" + IntegerToString(MagicNumber));
   RefreshDashboard();
   PublishRemoteStatus();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnTimer(void)
  {
   if(EnableRemoteControlBridge && !g_isTester)
     {
      ProcessRemoteControlCommands();
      PublishRemoteStatus();
     }
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   SavePersistentState();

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
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(ExecutionMode != EXEC_BROKER_ORDERS || g_exec == NULL)
      return;

   SManagedTrade closedTrade;
   bool didClose = false;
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
   if(g_exec == NULL)
      return;

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;

   if(!MathIsValidNumber(tick.bid) || !MathIsValidNumber(tick.ask) ||
      tick.bid <= 0.0 || tick.ask <= 0.0 || tick.ask < tick.bid || tick.time <= 0)
      return;

   SPerformanceStats st;
   g_perf.GetStats(st);
   g_portfolioRisk.OnNewTickOrDay(tick.time, st.totalRealizedNetPL);

   //--- 1. Monitor open positions (SL/TP in paper mode; floating sync + fallback close detection in broker mode)
   ProcessOpenPositions(tick);
   if(g_pendingSAR.active)
      ExecutePendingSAR(tick);

   //--- 2. Process pending pullback confirmation
   if(g_pullback.IsEnabled() && g_pullback.HasPending())
     {
      string slotErr = "";
      SPendingPullback pbPeek = g_pullback.GetPendingCopy();
      bool paperHalted = (ExecutionMode == EXEC_PAPER_TRADING && !EnablePaperTrading);
      if(g_safetyBlocked || paperHalted || !g_rtEnableTrading || g_groups.IsStoppedByLossLimit())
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

   //--- 3. Evaluate completed-candle EMA50 signal
   if(EnableRemoteControlBridge && !g_isTester && (TimeLocal() - g_lastStatusPublish) >= MathMax(1, RemoteControlPollSeconds))
      PublishRemoteStatus();

   double bar1ATR = 0.0;
   if(g_cfg.entrySignalMode != (int)ENTRY_SIGNAL_CROSSOVER && g_cfg.pbTouchATRMult > 0.0)
      g_volFilter.GetBar1ATR(bar1ATR);

   SCrossoverSignal sig;
   bool hasSignal = g_signal.Evaluate(g_ema, sig, bar1ATR);
   if(sig.validData && sig.isNewBar)
     {
      g_lastDisplayedEMA = sig.latestEMA;
      if(g_prof.enableLiqSwitch && g_prof.enablePureSweep && IsInLiquidityRegime(sig.signalCandleTime))
        {
         SCrossoverSignal liqSig = sig;
         if(DetectPureSweepBar1Signal(sig.latestEMA, liqSig))
            HandleCrossoverSignal(liqSig, tick);
         else
            SavePersistentState();
        }
      else if(hasSignal)
         HandleCrossoverSignal(sig, tick);
      else
         SavePersistentState();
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
double OnTester(void)
  {
   g_csv.FlushAll();

   SPerformanceStats st;
   g_perf.GetStats(st);

   int closedGroups = st.winningOpportunities + st.losingOpportunities + st.breakevenOpportunities;
   double winRate = (closedGroups > 0) ? ((double)st.winningOpportunities / (double)closedGroups * 100.0) : 0.0;
   double expectancy = (closedGroups > 0) ? (st.totalRealizedNetPL / (double)closedGroups) : 0.0;
   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();
   int openTrades = (g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0;

   Print("========== XAUUSD EMA50 PHASE 4 EA [" + g_cfg.experimentId + " | " + ExecutionModeToString(ExecutionMode) + "] ==========");
   Print("Opportunities Total/Acc/Rej: ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Groups Win/Loss/BE/Pending:  ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount(),
         " | WinRate=", DoubleToString(winRate, 2), "%");
   Print("Trades Closed/Open:          ", st.closedSimulatedPositions, "/", openTrades);
   Print("Total Gross P/L:             ", DoubleToString(st.totalRealizedGrossPL, 2));
   Print("Total Commission:            ", DoubleToString(st.totalCommission, 2));
   Print("Total Swap:                  ", DoubleToString(st.totalSwap, 2));
   Print("Total Net P/L (Trades):      ", DoubleToString(st.totalRealizedNetPL, 2));
   Print("Total Net P/L (Groups):      ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2));
   Print("Expectancy ($/Group):        ", DoubleToString(expectancy, 2));
   Print("Reconciliation Diff (T-G):   ", DoubleToString(diff, 4));
   Print("Max Floating Drawdown (Money):", DoubleToString(st.maxDrawdownMoney, 2));
   Print("Max Closed Drawdown (Money):  ", DoubleToString(st.maxClosedDrawdownMoney, 2));
   Print("Final Consecutive Losses:     ", g_groups.GetConsecutiveLosingGroups(),
         " | Stopped: ", (g_groups.IsStoppedByLossLimit() ? "YES" : "NO"));
   Print("====================================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
