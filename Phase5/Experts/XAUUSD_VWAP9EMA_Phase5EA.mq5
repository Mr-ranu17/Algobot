//+------------------------------------------------------------------+
//|                                          XAUUSD_VWAP9EMA_EA.mq5  |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.6   |
//|   INDEPENDENT VWAP + 9 EMA Crossover EA                          |
//|   Uses shared Phase 4 Execution/Risk/Recovery core               |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property description "Phase 5 Independent VWAP + 9 EMA Companion EA: Demo-locked Hedge CTrade execution, execution quality telemetry, R1-R8 recovery, StrategyPreset 1 default."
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

#include "..\Include\Strategies\VWAP9EMA\VWAPCalculator.mqh"
#include "..\Include\Strategies\VWAP9EMA\VWAP9EMASignal.mqh"

//+------------------------------------------------------------------+
enum ENUM_VWAP_SL_MODEL
  {
   VWAP_SL_ATR_MULTIPLE   = 0, // ATR(14) * SLATRMultiplier
   VWAP_SL_CANDLE_RANGE   = 1, // Crossover candle High/Low + % buffer
   VWAP_SL_FIXED_PRICE    = 2  // Fixed price distance ($) from entry
  };

enum ENUM_VWAP_PB_MODE
  {
   VWAP_PB_DISABLED         = 0, // Immediate entry on completed crossover
   VWAP_PB_RETRACE_RISK_PCT = 1, // Wait for X% retracement of (SignalEntry - SL)
   VWAP_PB_EMA9_TOUCH       = 2  // Wait for price pullback to bar's EMA9 level
  };

enum ENUM_VWAP_PRESET
  {
   VWAP_PRESET_CUSTOM                = 0, // Custom Manual Inputs (use all settings below)
   VWAP_PRESET_LON10_OVL_ATR5_RR20   = 1, // Recommended: London10 VWAP + Overlap 15-19 + ATR>=5 + 1:2 R:R
   VWAP_PRESET_LON10_OVL_ATR5_RR15   = 2, // Higher WR (~44%): London10 VWAP + Overlap 15-19 + ATR>=5 + 1:1.5
   VWAP_PRESET_LON10_OVL_ATR5_PB15   = 3, // Pullback 15%: London10 VWAP + Overlap 15-19 + ATR>=5 + 1:2
   VWAP_PRESET_BASE_24X7             = 4  // Original Baseline: Midnight Reset + 24/7 + 1:2 R:R
  };

//+------------------------------------------------------------------+
//| EA Inputs                                                        |
//+------------------------------------------------------------------+
input group "=== Phase 5 Execution Mode & Broker Safety ==="
input ENUM_EXECUTION_MODE ExecutionMode              = EXEC_PAPER_TRADING;       // Default ALWAYS Paper Trading (0=Paper, 1=Broker)
input bool                AllowRealAccountExecution  = false;                    // Safety lock: MUST remain false in Phase 5
input bool                RequireDemoAccountOnly     = true;                     // Phase 5 Guard: ONLY Demo accounts permitted in Broker mode
input long                MagicNumber                = P4_MAGIC_VWAP9EMA_DEFAULT;// Independent MagicNumber namespace (430000)
input ulong               BrokerDeviationPoints      = 30;                       // Max slippage deviation (points)
input int                 MaxOrderRetryAttempts      = 2;                        // Bounded retries on non-executed requotes
input double              MinFreeMarginReserveMoney  = 50.0;                     // Min free margin reserve ($)
input double              MinFreeMarginReservePct    = 10.0;                     // Min free margin reserve (% of equity)

input group "=== Phase 5B Mobile & Desktop Remote Control ==="
input bool                EnableRemoteControlBridge  = true;                     // Enable Mobile + Desktop JSON control bridge
input double              RemoteMinLotSize           = 0.01;                     // Min lot size allowed from Mobile/Desktop UI
input double              RemoteMaxLotSize           = 0.10;                     // Max safety lot cap allowed from Mobile/Desktop UI
input int                 RemoteControlPollSeconds   = 2;                        // OnTimer poll interval (seconds)
input bool                EnablePushNotifications    = true;                     // Send native MT5 mobile push notifications

input group "=== Master Switches & Strategy Preset ==="
input ENUM_VWAP_PRESET    StrategyPreset             = VWAP_PRESET_LON10_OVL_ATR5_RR20; // Preset selector (1=Verified Default, 0=Custom manual inputs)
input string              ExperimentID               = "VWAP9-P1-LON10-OVL";     // Log/report identifier
input bool                EnableTrading              = true;                     // Master ON/OFF (OFF pauses new trades, keeps managing open)

input group "=== VWAP + 9 EMA Strategy Parameters ==="
input ENUM_TIMEFRAMES     Timeframe                  = PERIOD_M5;                // Evaluation timeframe (completed candles only)
input int                 EMAPeriod                  = 9;                        // Fast EMA period (default 9)
input int                 VWAPResetHour              = 0;                        // Broker server reset hour (0 = server midnight)
input int                 VWAPMinWarmupBars          = 3;                        // Min valid-volume session bars before signal
input int                 ATRPeriod                  = 14;                       // ATR period for SL/filter metrics

input group "=== Optional Confirmation & Pullback Filters (Off by Default for Baseline) ==="
input ENUM_VWAP_PB_MODE   PullbackMode               = VWAP_PB_DISABLED;         // Pullback confirmation mode (0=Immediate, 1=RetraceRisk%, 2=EMA9Touch)
input double              PullbackRetracePct         = 25.0;                     // Retrace % of (SignalEntry - SL) when PullbackMode=1
input int                 PullbackExpiryBars         = 3;                        // Max bars to wait for pullback trigger
input bool                EnableTrendFilter          = false;                    // Align BUY/SELL with higher-timeframe EMA
input ENUM_TIMEFRAMES     TrendTimeframe             = PERIOD_H1;                // Higher timeframe for trend alignment
input int                 TrendEMAPeriod             = 50;                       // Trend EMA period
input bool                EnableCandleBodyFilter     = false;                    // Independent confirmation filter: Body/Range
input double              MinBodyToRangeRatio        = 0.40;                     // Min Body/Range if enabled
input bool                EnableATRRangeFilter       = false;                    // Optional ATR min/max regime filter
input double              MinATRPrice                = 1.50;                     // Min ATR14 ($) if ATR filter enabled
input double              MaxATRPrice                = 20.00;                    // Max ATR14 ($) if ATR filter enabled
input bool                EnableVWAPExtensionCap     = false;                    // Reject overextended crosses far from VWAP
input double              MaxCloseToVWAP_ATR         = 1.50;                     // Max |Close - VWAP| / ATR14 if enabled
input double              MaxAllowedSpreadPoints     = 35.0;                     // Max entry spread (points; 0=disabled)
input int                 CooldownMinutesAfterSignal = 0;                        // Cooldown minutes between accepted signals

input group "=== Session Filter (Broker Server HH:MM) ==="
input bool                EnableSessionFilter        = false;                    // Restrict new entries to configured session windows
input bool                EnableLondonSession        = true;                     // Window 1 (London Open ~13:30-17:30 IST = 10:00-14:00 EET)
input int                 LondonStartHour            = 10;                       // Window 1 start hour (0..23)
input int                 LondonStartMinute          = 0;                        // Window 1 start minute (0..59)
input int                 LondonEndHour              = 14;                       // Window 1 end hour exclusive (0..23)
input int                 LondonEndMinute            = 0;                        // Window 1 end minute (0..59)
input bool                EnableOverlapSession       = true;                     // Window 2 (London/NY Overlap ~18:30-22:30 IST = 15:00-19:00 EET)
input int                 OverlapStartHour           = 15;                       // Window 2 start hour (0..23)
input int                 OverlapStartMinute         = 0;                        // Window 2 start minute (0..59)
input int                 OverlapEndHour             = 19;                       // Window 2 end hour exclusive (0..23)
input int                 OverlapEndMinute           = 0;                        // Window 2 end minute (0..59)

input group "=== Position Sizing, SL & TP ==="
input double              LotSize                    = 0.01;                     // Lot size per trade
input int                 PositionsPerSignal         = 1;                        // Positions opened per accepted signal (1..16)
input ENUM_VWAP_SL_MODEL  StopLossModel              = VWAP_SL_ATR_MULTIPLE;     // SL calculation model
input double              SLATRMultiplier            = 1.50;                     // SL ATR multiple (if ATR model)
input double              SLCandleBufferPercent      = 10.0;                     // Buffer % (if Candle-Range model)
input double              FixedSLPriceDistance       = 2.00;                     // Fixed SL distance ($) (if Fixed model)
input double              RiskRewardRatio            = 2.00;                     // Reward/Risk ratio (TP = Risk * RiskRewardRatio)

input group "=== Risk, Concurrency & Protection ==="
input int                 MaxOpenGroups              = 1;                        // Maximum concurrent open groups/positions
input bool                AllowSimultaneousOpposite  = false;                    // False = no simultaneous opposing groups
input bool                EnableMaxGroupRisk         = false;                    // Single-group planned loss cap
input double              MaxGroupRiskMoney          = 50.0;                     // Max planned group risk ($)
input bool                EnablePortfolioOpenRiskCap = false;                    // Strategy open-risk cap
input double              MaxPortfolioOpenRiskMoney  = 100.0;                    // Max open SL risk for VWAP EA ($)
input bool                EnableSharedCrossEARiskCap = false;                    // Monitor combined EMA50 + Scalp + VWAP risk
input double              MaxSharedAccountOpenRiskMoney = 200.0;                 // Max combined managed-EA open SL risk ($)
input bool                EnableMaxDailyLoss         = true;                     // Daily loss halt
input double              MaxDailyLossMoney          = 100.0;                    // Max daily loss ($)
input bool                EnableMaxAccountDrawdown   = false;                    // Max floating DD halt
input double              MaxAccountDrawdownMoney    = 300.0;                    // Max DD ($)
input int                 MaximumConsecutiveLosses   = 3;                        // Consecutive losing groups before stop
input bool                ResetConsecutiveLossStop   = false;                    // Manual reset flag

input group "=== Simulation Costs (Paper Mode) ==="
input double              CommissionPerLotRoundTrip  = 7.0;                      // Simulated $7/lot round-trip commission (Paper mode)
input double              SlippagePointsPerSide      = 0.0;                      // Simulated slippage (points, Paper mode)
input bool                SimulateOvernightSwap      = true;                     // Accrue overnight swap in Paper mode

//+------------------------------------------------------------------+
//| Modules & State                                                  |
//+------------------------------------------------------------------+
CVWAP9EMASignal           g_signal;
CRiskManager              g_riskMgr;
CPortfolioRiskManager     g_portfolioRisk;
CPaperExecutionEngine     g_paperEngine;
CBrokerExecutionEngine    g_brokerEngine;
IExecutionEngine         *g_exec = NULL;
CTradeGroupManager        g_groups;
CTradeTransactionManager  g_txMgr;
CPositionRecoveryManager  g_recovery;
CPerformanceTracker       g_perf;
CCSVLogger                g_csv;
CPersistenceManager       g_persist;
CDashboard                g_dashboard;
CMobileControlBridge      g_ctrlBridge;
CNotificationManager      g_notify;

bool                      g_isTester       = false;
bool                      g_isVisualTester = false;
bool                      g_safetyBlocked  = false;
string                    g_safetyBlockMsg = "";
datetime                  g_lastAcceptedTime = 0;
double                    g_lastEMA9         = 0.0;
double                    g_lastVWAP         = 0.0;

bool                      g_rtEnableTrading   = true;
ENUM_VWAP_PRESET          g_rtStrategyPreset  = VWAP_PRESET_LON10_OVL_ATR5_RR20;
double                    g_rtLotSize         = 0.01;
bool                      g_rtUseCustomRR     = false;
double                    g_rtRiskRewardRatio = 2.00;
datetime                  g_lastStatusPublish = 0;

struct SVWAPResolvedConfig
  {
   string              expTag;
   ENUM_TIMEFRAMES     timeframe;
   int                 vwapResetHour;
   ENUM_VWAP_PB_MODE   pullbackMode;
   double              pullbackRetracePct;
   bool                enableTrendFilter;
   bool                enableCandleBodyFilter;
   bool                enableATRRangeFilter;
   double              minATRPrice;
   double              maxATRPrice;
   bool                enableVWAPExtensionCap;
   double              maxAllowedSpreadPts;
   int                 cooldownMinutesAfterSig;
   bool                enableSessionFilter;
   bool                enableLondonSession;
   int                 londonStartHour;
   int                 londonStartMinute;
   int                 londonEndHour;
   int                 londonEndMinute;
   bool                enableOverlapSession;
   int                 overlapStartHour;
   int                 overlapStartMinute;
   int                 overlapEndHour;
   int                 overlapEndMinute;
   ENUM_VWAP_SL_MODEL  stopLossModel;
   double              slATRMultiplier;
   double              riskRewardRatio;
  };
SVWAPResolvedConfig       g_cfg;

struct SVWAPPendingPB
  {
   bool             active;
   long             oppId;
   SVWAP9EMASignal  sig;
   double           stopLoss;
   double           targetPrice;
   datetime         queuedBar0Time;
   int              barsElapsed;
  };
SVWAPPendingPB            g_pendingPB;

//+------------------------------------------------------------------+
void ResolveVWAPConfig(void)
  {
   g_cfg.expTag                  = ExperimentID;
   g_cfg.timeframe               = Timeframe;
   g_cfg.vwapResetHour           = VWAPResetHour;
   g_cfg.pullbackMode            = PullbackMode;
   g_cfg.pullbackRetracePct      = PullbackRetracePct;
   g_cfg.enableTrendFilter       = EnableTrendFilter;
   g_cfg.enableCandleBodyFilter  = EnableCandleBodyFilter;
   g_cfg.enableATRRangeFilter    = EnableATRRangeFilter;
   g_cfg.minATRPrice             = MinATRPrice;
   g_cfg.maxATRPrice             = MaxATRPrice;
   g_cfg.enableVWAPExtensionCap  = EnableVWAPExtensionCap;
   g_cfg.maxAllowedSpreadPts     = MaxAllowedSpreadPoints;
   g_cfg.cooldownMinutesAfterSig = CooldownMinutesAfterSignal;
   g_cfg.enableSessionFilter     = EnableSessionFilter;
   g_cfg.enableLondonSession     = EnableLondonSession;
   g_cfg.londonStartHour         = LondonStartHour;
   g_cfg.londonStartMinute       = LondonStartMinute;
   g_cfg.londonEndHour           = LondonEndHour;
   g_cfg.londonEndMinute         = LondonEndMinute;
   g_cfg.enableOverlapSession    = EnableOverlapSession;
   g_cfg.overlapStartHour        = OverlapStartHour;
   g_cfg.overlapStartMinute      = OverlapStartMinute;
   g_cfg.overlapEndHour          = OverlapEndHour;
   g_cfg.overlapEndMinute        = OverlapEndMinute;
   g_cfg.stopLossModel           = StopLossModel;
   g_cfg.slATRMultiplier         = SLATRMultiplier;
   g_cfg.riskRewardRatio         = g_rtRiskRewardRatio;

   if(g_rtStrategyPreset == VWAP_PRESET_LON10_OVL_ATR5_RR20 ||
      g_rtStrategyPreset == VWAP_PRESET_LON10_OVL_ATR5_RR15 ||
      g_rtStrategyPreset == VWAP_PRESET_LON10_OVL_ATR5_PB15)
     {
      g_cfg.timeframe               = PERIOD_M5;
      g_cfg.vwapResetHour           = 10;
      g_cfg.enableTrendFilter       = false;
      g_cfg.enableCandleBodyFilter  = false;
      g_cfg.enableATRRangeFilter    = true;
      g_cfg.minATRPrice             = 5.00;
      g_cfg.maxATRPrice             = 25.00;
      g_cfg.enableVWAPExtensionCap  = false;
      g_cfg.maxAllowedSpreadPts     = 35.0;
      g_cfg.cooldownMinutesAfterSig = 0;
      g_cfg.enableSessionFilter     = true;
      g_cfg.enableLondonSession     = false;
      g_cfg.enableOverlapSession    = true;
      g_cfg.overlapStartHour        = 15;
      g_cfg.overlapStartMinute      = 0;
      g_cfg.overlapEndHour          = 19;
      g_cfg.overlapEndMinute        = 0;
      g_cfg.stopLossModel           = VWAP_SL_ATR_MULTIPLE;
      g_cfg.slATRMultiplier         = 1.50;

      if(g_rtStrategyPreset == VWAP_PRESET_LON10_OVL_ATR5_RR20)
        {
         g_cfg.pullbackMode    = VWAP_PB_DISABLED;
         g_cfg.riskRewardRatio = 2.00;
         if(ExperimentID == "VWAP9-P1-LON10-OVL") g_cfg.expTag = "VWAP9-P1-OVL-ATR5-1TO2";
        }
      else if(g_rtStrategyPreset == VWAP_PRESET_LON10_OVL_ATR5_RR15)
        {
         g_cfg.pullbackMode    = VWAP_PB_DISABLED;
         g_cfg.riskRewardRatio = 1.50;
         if(ExperimentID == "VWAP9-P1-LON10-OVL") g_cfg.expTag = "VWAP9-P2-OVL-ATR5-1TO15";
        }
      else
        {
         g_cfg.pullbackMode       = VWAP_PB_RETRACE_RISK_PCT;
         g_cfg.pullbackRetracePct = 15.0;
         g_cfg.riskRewardRatio    = 2.00;
         if(ExperimentID == "VWAP9-P1-LON10-OVL") g_cfg.expTag = "VWAP9-P3-OVL-ATR5-PB15";
        }
     }
   else if(g_rtStrategyPreset == VWAP_PRESET_BASE_24X7)
     {
      g_cfg.timeframe               = PERIOD_M5;
      g_cfg.vwapResetHour           = 0;
      g_cfg.pullbackMode            = VWAP_PB_DISABLED;
      g_cfg.enableTrendFilter       = false;
      g_cfg.enableCandleBodyFilter  = false;
      g_cfg.enableATRRangeFilter    = false;
      g_cfg.enableVWAPExtensionCap  = false;
      g_cfg.maxAllowedSpreadPts     = 35.0;
      g_cfg.cooldownMinutesAfterSig = 0;
      g_cfg.enableSessionFilter     = false;
      g_cfg.stopLossModel           = VWAP_SL_ATR_MULTIPLE;
      g_cfg.slATRMultiplier         = 1.50;
      g_cfg.riskRewardRatio         = 2.00;
      if(ExperimentID == "VWAP9-P1-LON10-OVL") g_cfg.expTag = "VWAP9-P4-BASE-24X7";
     }

   if(g_rtUseCustomRR && g_rtRiskRewardRatio > 0.0)
      g_cfg.riskRewardRatio = g_rtRiskRewardRatio;
  }

//+------------------------------------------------------------------+
void ResetPendingPB(void)
  {
   g_pendingPB.active         = false;
   g_pendingPB.oppId          = 0;
   ResetVWAP9EMASignal(g_pendingPB.sig);
   g_pendingPB.stopLoss       = 0.0;
   g_pendingPB.targetPrice    = 0.0;
   g_pendingPB.queuedBar0Time = 0;
   g_pendingPB.barsElapsed    = 0;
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
   if(!g_cfg.enableSessionFilter) return true;
   MqlDateTime sdt;
   TimeToStruct(tm, sdt);
   int mod = sdt.hour * 60 + sdt.min;
   if(g_cfg.enableLondonSession && IsMinuteOfDayInRange(mod, g_cfg.londonStartHour, g_cfg.londonStartMinute, g_cfg.londonEndHour, g_cfg.londonEndMinute))
      return true;
   if(g_cfg.enableOverlapSession && IsMinuteOfDayInRange(mod, g_cfg.overlapStartHour, g_cfg.overlapStartMinute, g_cfg.overlapEndHour, g_cfg.overlapEndMinute))
      return true;
   return false;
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
   if(!g_rtEnableTrading)
     {
      outText  = "OFF (New Entries Paused)";
      outColor = clrGold;
      return;
     }
   outText  = (ExecutionMode == EXEC_BROKER_ORDERS) ? "ON (Broker VWAP)" : "ON (Paper VWAP)";
   outColor = clrLimeGreen;
  }

//+------------------------------------------------------------------+
string GetVWAPPresetLabel(const ENUM_VWAP_PRESET p)
  {
   switch(p)
     {
      case VWAP_PRESET_CUSTOM:              return "0: Custom Manual";
      case VWAP_PRESET_LON10_OVL_ATR5_RR20: return "1: Lon10+Ovl+ATR5+1:2 RR";
      case VWAP_PRESET_LON10_OVL_ATR5_RR15: return "2: Lon10+Ovl+ATR5+1:1.5 RR";
      case VWAP_PRESET_LON10_OVL_ATR5_PB15: return "3: Lon10+Ovl+ATR5+15% PB";
      case VWAP_PRESET_BASE_24X7:           return "4: Baseline 24/7";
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
   st.eaName              = "VWAP + 9 EMA Companion";
   st.eaKey               = "vwap";
   st.magicNumber         = MagicNumber;
   st.symbol              = _Symbol;
   st.timeframe           = EnumToString(g_cfg.timeframe);
   st.executionMode       = ExecutionModeToString(ExecutionMode);
   st.demoOnlyLocked      = RequireDemoAccountOnly;
   st.allowRealLocked     = !AllowRealAccountExecution;
   st.enableTrading       = g_rtEnableTrading;
   st.eaStatusText        = statusText;
   st.activeProfile       = (int)g_rtStrategyPreset;
   st.activeProfileLabel  = GetVWAPPresetLabel(g_rtStrategyPreset);
   st.experimentPreset    = 0;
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

   string statusText = ""; color statusClr = clrWhite;
   GetStatusPresentation(statusText, statusClr);

   SPerformanceStats stats;
   g_perf.GetStats(stats);
   SExecutionSummary execStats;
   g_perf.GetExecutionSummary(execStats);

   string val = (g_lastVWAP > 0.0)
                ? ("E9=" + DoubleToString(g_lastEMA9, _Digits) + " | VWAP=" + DoubleToString(g_lastVWAP, _Digits))
                : "Warming up...";

   int openPos    = (g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0;
   double floatPL = (g_exec != NULL) ? g_exec.GetTotalFloatingPL() : 0.0;
   string recText = (ExecutionMode == EXEC_BROKER_ORDERS)
                    ? (g_recovery.IsReconciled() ? "RECONCILED" : "PENDING")
                    : "PAPER-SIM";

   g_dashboard.UpdatePhase5(statusText, statusClr, "EMA9 / VWAP:   ", val, stats, execStats,
                            openPos, g_groups.GetPendingGroupCount(),
                            g_groups.GetConsecutiveLosingGroups(),
                            g_groups.GetMaxConsecutiveLosingGroups(), floatPL, recText);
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
      g_perf.RecordGroupFinalized(finGrp);
      g_csv.LogOpportunity(finGrp);
      g_csv.LogEvent("GROUP_CLOSED", finGrp.opportunityId,
                     "Result=" + GroupResultToString(finGrp.resultClass) +
                     " NetPL=" + DoubleToString(finGrp.actualGroupNetPL, 2) +
                     " ConsecLosses=" + IntegerToString(finGrp.consecutiveLossCountAfter));

      if(trigStop)
        {
         string msg = "VWAP+EMA9 stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                      " consecutive losing groups. Manual reset required.";
         Print("[XAUUSD_VWAP9EMA_Phase5EA] ", msg);
         g_csv.LogEvent("LOSS_LIMIT_STOP", finGrp.opportunityId, msg);
         g_notify.SendAlert("HALT_3LOSS", msg, true);
        }
      else
        {
         g_notify.SendAlert("GROUP_CLOSE",
                            GroupResultToString(finGrp.resultClass) +
                            " G#" + IntegerToString(finGrp.opportunityId) +
                            " Net=$" + DoubleToString(finGrp.actualGroupNetPL, 2) +
                            " Streak=" + IntegerToString(g_groups.GetConsecutiveLosingGroups()) +
                            "/" + IntegerToString(g_groups.GetMaxConsecutiveLosingGroups()));
        }
      PublishRemoteStatus();
     }
  }

//+------------------------------------------------------------------+
void LogRejectedSignal(const long oppId, const SVWAP9EMASignal &sig, const double sl,
                       const double plannedRisk, const string reason)
  {
   g_perf.RecordOpportunityRejected(reason);

   SOpportunityGroup rej;
   ResetOpportunityGroup(rej);
   rej.opportunityId            = oppId;
   rej.magicNumber              = MagicNumber;
   rej.executionMode            = ExecutionMode;
   rej.direction                = sig.direction;
   rej.signalCandleTime         = sig.signalBarTime;
   rej.emaValue                 = sig.ema9Latest;
   rej.previousEMA              = sig.vwapLatest;
   rej.previousClose            = sig.prevClose;
   rej.latestClose              = sig.latestClose;
   rej.crossoverHigh            = sig.candleHigh;
   rej.crossoverLow             = sig.candleLow;
   rej.crossoverBody            = sig.candleBody;
   rej.bodyToRangeRatio         = sig.bodyToRangeRatio;
   rej.atr14                    = sig.atr14;
   rej.stopLoss                 = sl;
   rej.plannedGroupRisk         = plannedRisk;
   rej.resultClass              = GROUP_REJECTED;
   rej.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   rej.rejectionReason          = reason;

   g_csv.LogOpportunity(rej);
   g_csv.LogEvent("SIGNAL_REJECTED", oppId, SignalDirectionToString(sig.direction) + " | " + reason);
   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalBarTime,
                                sig.candleLow, sig.candleHigh, sl, 0.0, false, reason);
   SavePersistentState();
  }

//+------------------------------------------------------------------+
bool ComputeSLTP(const SVWAP9EMASignal &sig, const double entryPrice,
                   double &outSL, double &outTP, string &outErr)
  {
   outSL  = 0.0;
   outTP  = 0.0;
   outErr = "";

   if(entryPrice <= 0.0 || g_cfg.riskRewardRatio <= 0.0)
     {
      outErr = "Invalid entry price or RiskRewardRatio";
      return false;
     }

   if(g_cfg.stopLossModel == VWAP_SL_ATR_MULTIPLE)
     {
      double dist = P4NormalizePriceToTick(_Symbol, sig.atr14 * g_cfg.slATRMultiplier);
      if(dist <= 0.0) { outErr = "ATR SL distance <= 0"; return false; }
      outSL = (sig.direction == SIGNAL_BUY) ? (entryPrice - dist) : (entryPrice + dist);
     }
   else if(g_cfg.stopLossModel == VWAP_SL_CANDLE_RANGE)
     {
      double rng = sig.candleHigh - sig.candleLow;
      if(rng <= 0.0) { outErr = "Zero crossover candle range for SL"; return false; }
      double buf = MathMax(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE), rng * (SLCandleBufferPercent / 100.0));
      outSL = (sig.direction == SIGNAL_BUY) ? (sig.candleLow - buf) : (sig.candleHigh + buf);
     }
   else // VWAP_SL_FIXED_PRICE
     {
      if(FixedSLPriceDistance <= 0.0) { outErr = "FixedSLPriceDistance <= 0"; return false; }
      outSL = (sig.direction == SIGNAL_BUY) ? (entryPrice - FixedSLPriceDistance) : (entryPrice + FixedSLPriceDistance);
     }

   outSL = P4NormalizePriceToTick(_Symbol, outSL);
   if(outSL <= 0.0) { outErr = "Calculated SL <= 0"; return false; }

   double riskDist = (sig.direction == SIGNAL_BUY) ? (entryPrice - outSL) : (outSL - entryPrice);
   if(riskDist <= 0.0)
     {
      outErr = "SL lies on wrong side of entry price";
      return false;
     }

   outTP = (sig.direction == SIGNAL_BUY)
           ? P4NormalizePriceToTick(_Symbol, entryPrice + riskDist * g_cfg.riskRewardRatio)
           : P4NormalizePriceToTick(_Symbol, entryPrice - riskDist * g_cfg.riskRewardRatio);

   if(outTP <= 0.0)
     {
      outErr = "Calculated TP <= 0";
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
void HandleVWAPSignal(const SVWAP9EMASignal &sig, const MqlTick &tick)
  {
   long oppId = g_groups.AllocateOpportunityId();
   g_perf.RecordSignalSeen(sig.direction, sig.signalBarTime);

   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult safety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, safety, RequireDemoAccountOnly))
        {
         g_safetyBlocked  = true;
         g_safetyBlockMsg = safety.rejectReason;
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "[SafetyLock] " + safety.rejectReason);
         return;
        }
      g_safetyBlocked  = false;
      g_safetyBlockMsg = "";

      if(!g_recovery.IsReconciled())
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Blocked: broker positions not yet reconciled");
         return;
        }
     }

   if(!g_rtEnableTrading)
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0, "New entries paused (EnableTrading=false)");
      return;
     }

   if(!IsWithinAllowedSessions(tick.time))
     {
      MqlDateTime sdt;
      TimeToStruct(tick.time, sdt);
      LogRejectedSignal(oppId, sig, 0.0, 0.0,
                        StringFormat("Outside allowed session windows (Server=%02d:%02d)", sdt.hour, sdt.min));
      return;
     }

   if(g_groups.IsStoppedByLossLimit())
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0,
                        "Stopped after " + IntegerToString(g_groups.GetConsecutiveLosingGroups()) + " losing groups");
      return;
     }

   if(g_lastAcceptedTime > 0 && g_cfg.cooldownMinutesAfterSig > 0)
     {
      int elapsed = (int)(tick.time - g_lastAcceptedTime);
      if(elapsed < g_cfg.cooldownMinutesAfterSig * 60)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Signal cooldown active");
         return;
        }
     }

   if(g_cfg.enableTrendFilter)
     {
      if(sig.trendEMA <= 0.0 || sig.trendClose <= 0.0)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Trend EMA warm-up incomplete");
         return;
        }
      if(sig.direction == SIGNAL_BUY && sig.trendClose <= sig.trendEMA)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Counter-trend BUY blocked by HTF EMA");
         return;
        }
      if(sig.direction == SIGNAL_SELL && sig.trendClose >= sig.trendEMA)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Counter-trend SELL blocked by HTF EMA");
         return;
        }
     }

   if(g_cfg.enableATRRangeFilter && (sig.atr14 < g_cfg.minATRPrice || sig.atr14 > g_cfg.maxATRPrice))
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0,
                        "ATR (" + DoubleToString(sig.atr14, 2) + ") outside [" +
                        DoubleToString(g_cfg.minATRPrice, 2) + "," + DoubleToString(g_cfg.maxATRPrice, 2) + "]");
      return;
     }

   if(g_cfg.enableVWAPExtensionCap && sig.atr14 > 0.0)
     {
      double vwDistATR = MathAbs(sig.latestClose - sig.vwapLatest) / sig.atr14;
      if(vwDistATR > MaxCloseToVWAP_ATR)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0,
                           "VWAP extension (" + DoubleToString(vwDistATR, 2) + " ATR > " +
                           DoubleToString(MaxCloseToVWAP_ATR, 2) + ")");
         return;
        }
     }

   if(g_cfg.enableCandleBodyFilter && sig.bodyToRangeRatio < MinBodyToRangeRatio)
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0,
                        "Body/Range (" + DoubleToString(sig.bodyToRangeRatio, 2) + ") < min (" +
                        DoubleToString(MinBodyToRangeRatio, 2) + ")");
      return;
     }

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double curSpreadPts = (pt > 0.0) ? ((tick.ask - tick.bid) / pt) : 0.0;
   if(g_cfg.maxAllowedSpreadPts > 0.0 && curSpreadPts > g_cfg.maxAllowedSpreadPts)
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0,
                        "Spread (" + DoubleToString(curSpreadPts, 1) + " pts) > max (" + DoubleToString(g_cfg.maxAllowedSpreadPts, 1) + ")");
      return;
     }

   if(!AllowSimultaneousOpposite)
     {
      ENUM_SIGNAL_DIRECTION oppDir = (sig.direction == SIGNAL_BUY) ? SIGNAL_SELL : SIGNAL_BUY;
      if(g_groups.CountPendingByDirection(oppDir) > 0)
        {
         LogRejectedSignal(oppId, sig, 0.0, 0.0, "Opposite direction VWAP group active");
         return;
        }
     }

   double rawQuote = (sig.direction == SIGNAL_BUY) ? tick.ask : tick.bid;
   double entryPrice = (ExecutionMode == EXEC_PAPER_TRADING)
                       ? g_riskMgr.ApplyEntrySlippage(sig.direction, rawQuote)
                       : P4NormalizePriceToTick(_Symbol, rawQuote);

   double sl = 0.0, tp = 0.0; string lvlErr = "";
   if(!ComputeSLTP(sig, entryPrice, sl, tp, lvlErr))
     {
      LogRejectedSignal(oppId, sig, 0.0, 0.0, lvlErr);
      return;
     }

   //--- If pullback mode is active, queue setup instead of chasing immediate entry
   if(g_cfg.pullbackMode != VWAP_PB_DISABLED)
     {
      if(g_pendingPB.active)
        {
         LogRejectedSignal(g_pendingPB.oppId, g_pendingPB.sig, g_pendingPB.stopLoss, 0.0,
                           "Pullback cancelled: superseded by new crossover signal");
         ResetPendingPB();
        }

      double pbTarget = 0.0;
      if(g_cfg.pullbackMode == VWAP_PB_RETRACE_RISK_PCT)
        {
         double dist = MathAbs(entryPrice - sl);
         double off  = dist * (g_cfg.pullbackRetracePct / 100.0);
         pbTarget = (sig.direction == SIGNAL_BUY) ? P4NormalizePriceToTick(_Symbol, entryPrice - off)
                                                  : P4NormalizePriceToTick(_Symbol, entryPrice + off);
        }
      else // VWAP_PB_EMA9_TOUCH
        {
         pbTarget = P4NormalizePriceToTick(_Symbol, sig.ema9Latest);
        }

      bool validPB = (sig.direction == SIGNAL_BUY) ? (pbTarget > sl && pbTarget > 0.0)
                                                   : (pbTarget < sl && pbTarget > 0.0);
      if(!validPB)
        {
         LogRejectedSignal(oppId, sig, sl, 0.0, "Invalid pullback target relative to SL");
         return;
        }

      g_pendingPB.active         = true;
      g_pendingPB.oppId          = oppId;
      g_pendingPB.sig            = sig;
      g_pendingPB.stopLoss       = sl;
      g_pendingPB.targetPrice    = pbTarget;
      g_pendingPB.queuedBar0Time = iTime(_Symbol, g_cfg.timeframe, 0);
      g_pendingPB.barsElapsed    = 0;

      g_csv.LogEvent("PULLBACK_QUEUED", oppId,
                     SignalDirectionToString(sig.direction) + " Target=" + DoubleToString(pbTarget, _Digits) +
                     " SL=" + DoubleToString(sl, _Digits));
      return;
     }

   ExecuteVWAPEntry(oppId, sig, tick, entryPrice, sl, tp, curSpreadPts);
  }

//+------------------------------------------------------------------+
void ExecuteVWAPEntry(const long oppId, const SVWAP9EMASignal &sig, const MqlTick &tick,
                      const double entryPrice, const double sl, const double tp, const double curSpreadPts)
  {

   int n = PositionsPerSignal;
   double lots[], entries[], tps[];
   string cmts[];
   ArrayResize(lots, n); ArrayResize(entries, n);
   ArrayResize(tps, n);  ArrayResize(cmts, n);

   for(int i = 0; i < n; i++)
     {
      entries[i] = P4NormalizePriceToTick(_Symbol, entryPrice);
      tps[i]     = tp;
      cmts[i]    = BuildGroupOrderComment("V", oppId, i);
     }

   SGroupRiskCheck riskCheck;
   if(!g_riskMgr.EvaluateOpportunityRisk(sig.direction, g_rtLotSize, n, entries, sl,
                                         g_groups.GetConsecutiveLosingGroups(),
                                         g_groups.IsStoppedByLossLimit(),
                                         (ExecutionMode == EXEC_BROKER_ORDERS), riskCheck))
     {
      LogRejectedSignal(oppId, sig, sl, riskCheck.totalGroupRiskMoney, riskCheck.rejectReason);
      return;
     }

   for(int i = 0; i < n; i++)
      lots[i] = riskCheck.normalizedLotPerTrade;

   SPerformanceStats st;
   g_perf.GetStats(st);
   SPortfolioCheckResult portRes;
   if(!g_portfolioRisk.EvaluatePortfolioEntry(sig.direction, riskCheck.totalGroupRiskMoney,
                                              g_groups, *g_exec, g_riskMgr, _Symbol, MagicNumber,
                                              st.totalRealizedNetPL, g_exec.GetTotalFloatingPL(),
                                              st.maxDrawdownMoney, portRes))
     {
      LogRejectedSignal(oppId, sig, sl, riskCheck.totalGroupRiskMoney, portRes.rejectReason);
      return;
     }

   datetime entryTime = (tick.time > 0) ? tick.time : TimeCurrent();
   SExecutionGroupResult execRes;
   long createdIds[];
   string execErr = "";
   g_exec.SetSignalTimestampUs(GetMicrosecondCount());
   bool ok = g_exec.OpenGroup(oppId, sig.direction, n, lots, entries, sl, tps,
                              entryTime, curSpreadPts, cmts, execRes, createdIds, execErr);

   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      for(int fi = 0; fi < execRes.requestedCount; fi++)
        {
         if(execRes.fills[fi].requestedLot > 0.0 || execRes.fills[fi].errorMessage != "" || execRes.fills[fi].success)
           {
            g_perf.RecordExecutionFill(execRes.fills[fi], entryTime);
            g_csv.LogExecutionQuality(MagicNumber, oppId, sig.direction,
                                      sig.signalBarTime, entryTime, execRes.fills[fi]);
           }
        }
     }

   if(!ok && execRes.filledCount == 0)
     {
      if(execRes.uncertainState) g_recovery.MarkUnreconciled();
      LogRejectedSignal(oppId, sig, sl, riskCheck.totalGroupRiskMoney, execErr);
      return;
     }

   int actualCount = execRes.filledCount > 0 ? execRes.filledCount : n;

   SOpportunityGroup grp;
   ResetOpportunityGroup(grp);
   grp.opportunityId             = oppId;
   grp.magicNumber               = MagicNumber;
   grp.executionMode             = ExecutionMode;
   grp.direction                 = sig.direction;
   grp.signalCandleTime          = sig.signalBarTime;
   grp.entryTime                 = entryTime;
   grp.emaValue                  = sig.ema9Latest;
   grp.previousEMA               = sig.vwapLatest;
   grp.previousClose             = sig.prevClose;
   grp.latestClose               = sig.latestClose;
   grp.crossoverHigh             = sig.candleHigh;
   grp.crossoverLow              = sig.candleLow;
   grp.crossoverBody             = sig.candleBody;
   grp.bodyToRangeRatio          = sig.bodyToRangeRatio;
   grp.atr14                     = sig.atr14;
   grp.stopLoss                  = sl;
   grp.expectedTradeCount        = actualCount;
   grp.partialFillDetected       = execRes.partialExecution || !ok;
   grp.plannedGroupRisk          = riskCheck.totalGroupRiskMoney;
   grp.portfolioOpenRiskAtEntry  = portRes.projectedOpenRiskMoney;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = g_groups.GetConsecutiveLosingGroups();
   grp.rejectionReason           = (!ok) ? ("PARTIAL_EXECUTION: " + execErr) : "";

   int slot = 0;
   for(int i = 0; i < n && slot < P4_MAX_GROUP_TRADES; i++)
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

   g_lastAcceptedTime = entryTime;
   g_groups.RegisterActiveGroup(grp);
   g_perf.RecordOpportunityAccepted();
   g_csv.LogEvent("GROUP_OPENED", oppId,
                  SignalDirectionToString(sig.direction) +
                  " EMA9=" + DoubleToString(sig.ema9Latest, _Digits) +
                  " VWAP=" + DoubleToString(sig.vwapLatest, _Digits) +
                  " Entry=" + DoubleToString(grp.entryPrices[0], _Digits) +
                  " SL=" + DoubleToString(sl, _Digits) +
                  " TP=" + DoubleToString(tp, _Digits));

   g_dashboard.DrawSignalMarker(oppId, sig.direction, sig.signalBarTime,
                                sig.candleLow, sig.candleHigh, sl, tp, true, "");
   g_notify.SendAlert("OPEN",
                      SignalDirectionToString(sig.direction) + " " + IntegerToString(actualCount) +
                      "x" + DoubleToString(grp.lotSizes[0], 2) +
                      " @ " + DoubleToString(grp.entryPrices[0], _Digits) +
                      " SL=" + DoubleToString(sl, _Digits) +
                      " TP=" + DoubleToString(tp, _Digits));
   SavePersistentState();
   PublishRemoteStatus();
  }

//+------------------------------------------------------------------+
void CheckPendingPullback(const MqlTick &tick)
  {
   if(!g_pendingPB.active) return;

   datetime bar0 = iTime(_Symbol, g_cfg.timeframe, 0);
   if(bar0 > g_pendingPB.queuedBar0Time)
     {
      g_pendingPB.queuedBar0Time = bar0;
      g_pendingPB.barsElapsed++;
      if(g_pendingPB.barsElapsed >= PullbackExpiryBars)
        {
         LogRejectedSignal(g_pendingPB.oppId, g_pendingPB.sig, g_pendingPB.stopLoss, 0.0,
                           "Pullback expired after " + IntegerToString(PullbackExpiryBars) + " bars");
         ResetPendingPB();
         return;
        }
     }

   ENUM_SIGNAL_DIRECTION dir = g_pendingPB.sig.direction;
   double marketEntry = (dir == SIGNAL_BUY) ? tick.ask : tick.bid;

   if((dir == SIGNAL_BUY && tick.bid <= g_pendingPB.stopLoss) ||
      (dir == SIGNAL_SELL && tick.ask >= g_pendingPB.stopLoss))
     {
      LogRejectedSignal(g_pendingPB.oppId, g_pendingPB.sig, g_pendingPB.stopLoss, 0.0,
                        "Pullback invalidated (price reached SL before entry)");
      ResetPendingPB();
      return;
     }

   bool triggered = false;
   if(dir == SIGNAL_BUY && marketEntry <= g_pendingPB.targetPrice && marketEntry > g_pendingPB.stopLoss)
      triggered = true;
   else if(dir == SIGNAL_SELL && marketEntry >= g_pendingPB.targetPrice && marketEntry < g_pendingPB.stopLoss)
      triggered = true;

   if(!triggered) return;

   // Capture and clear pending setup before entering
   long oppId = g_pendingPB.oppId;
   SVWAP9EMASignal sig = g_pendingPB.sig;
   double sl = g_pendingPB.stopLoss;
   ResetPendingPB();

   if(!IsWithinAllowedSessions(tick.time))
     {
      LogRejectedSignal(oppId, sig, sl, 0.0, "Pullback triggered outside session windows");
      return;
     }

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double curSpreadPts = (pt > 0.0) ? ((tick.ask - tick.bid) / pt) : 0.0;
   if(g_cfg.maxAllowedSpreadPts > 0.0 && curSpreadPts > g_cfg.maxAllowedSpreadPts)
     {
      LogRejectedSignal(oppId, sig, sl, 0.0,
                        "Spread (" + DoubleToString(curSpreadPts, 1) + " pts) > max (" + DoubleToString(g_cfg.maxAllowedSpreadPts, 1) + ")");
      return;
     }

   double entryPrice = (ExecutionMode == EXEC_PAPER_TRADING)
                       ? g_riskMgr.ApplyEntrySlippage(dir, marketEntry)
                       : P4NormalizePriceToTick(_Symbol, marketEntry);

   if(g_cfg.stopLossModel == VWAP_SL_FIXED_PRICE && FixedSLPriceDistance > 0.0)
      sl = P4NormalizePriceToTick(_Symbol, (dir == SIGNAL_BUY) ? (entryPrice - FixedSLPriceDistance) : (entryPrice + FixedSLPriceDistance));

   double riskDist = (dir == SIGNAL_BUY) ? (entryPrice - sl) : (sl - entryPrice);
   if(riskDist <= 0.0)
     {
      LogRejectedSignal(oppId, sig, sl, 0.0, "Pullback entry on wrong side of SL");
      return;
     }
   double tp = (dir == SIGNAL_BUY)
               ? P4NormalizePriceToTick(_Symbol, entryPrice + riskDist * g_cfg.riskRewardRatio)
               : P4NormalizePriceToTick(_Symbol, entryPrice - riskDist * g_cfg.riskRewardRatio);

   ExecuteVWAPEntry(oppId, sig, tick, entryPrice, sl, tp, curSpreadPts);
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

   g_rtEnableTrading   = cmd.enableTrading;
   g_rtStrategyPreset  = (ENUM_VWAP_PRESET)cmd.profileOrPreset;
   g_rtLotSize         = cmd.lotSize;
   g_rtUseCustomRR     = cmd.useCustomRR;
   g_rtRiskRewardRatio = cmd.riskRewardRatio;

   ResolveVWAPConfig();

   string resMsg = "Applied #" + IntegerToString(cmd.commandSeq) + " from " + cmd.sourceClient +
                   ": Trading=" + (g_rtEnableTrading ? "ON" : "OFF") +
                   " Preset=" + IntegerToString((int)g_rtStrategyPreset) +
                   " Lot=" + DoubleToString(g_rtLotSize, 2) +
                   " RR=" + (g_rtUseCustomRR ? DoubleToString(g_rtRiskRewardRatio, 2) : DoubleToString(g_cfg.riskRewardRatio, 2));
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
   g_lastAcceptedTime = 0;
   ResetPendingPB();

   g_rtEnableTrading   = EnableTrading;
   g_rtStrategyPreset  = StrategyPreset;
   g_rtLotSize         = LotSize;
   g_rtUseCustomRR     = false;
   g_rtRiskRewardRatio = RiskRewardRatio;

   ResolveVWAPConfig();

   if(MagicNumber <= 0 || EMAPeriod < 2 || g_cfg.vwapResetHour < 0 || g_cfg.vwapResetHour > 23 ||
      VWAPMinWarmupBars < 1 || LotSize <= 0.0 || PositionsPerSignal < 1 ||
      PositionsPerSignal > P4_MAX_GROUP_TRADES || MaxOpenGroups < 1 || g_cfg.riskRewardRatio <= 0.0 ||
      g_cfg.pullbackRetracePct <= 0.0 || g_cfg.pullbackRetracePct > 90.0 || PullbackExpiryBars < 1 ||
      g_cfg.londonStartHour < 0 || g_cfg.londonStartHour > 23 || g_cfg.londonEndHour < 0 || g_cfg.londonEndHour > 23 ||
      g_cfg.londonStartMinute < 0 || g_cfg.londonStartMinute > 59 || g_cfg.londonEndMinute < 0 || g_cfg.londonEndMinute > 59 ||
      g_cfg.overlapStartHour < 0 || g_cfg.overlapStartHour > 23 || g_cfg.overlapEndHour < 0 || g_cfg.overlapEndHour > 23 ||
      g_cfg.overlapStartMinute < 0 || g_cfg.overlapStartMinute > 59 || g_cfg.overlapEndMinute < 0 || g_cfg.overlapEndMinute > 59)
     {
      Print("[XAUUSD_VWAP9EMA_EA] Invalid input parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_signal.Init(_Symbol, g_cfg.timeframe, EMAPeriod, g_cfg.vwapResetHour, VWAPMinWarmupBars, ATRPeriod, 0,
                     g_cfg.enableTrendFilter, TrendTimeframe, TrendEMAPeriod))
      return INIT_FAILED;

   double effComm = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : CommissionPerLotRoundTrip;
   double effSlip = (ExecutionMode == EXEC_BROKER_ORDERS) ? 0.0 : SlippagePointsPerSide;
   bool   effSwap = (ExecutionMode == EXEC_BROKER_ORDERS) ? false : SimulateOvernightSwap;

   g_riskMgr.Init(_Symbol, EnableMaxGroupRisk, MaxGroupRiskMoney, MaximumConsecutiveLosses, effComm, effSlip, effSwap);

   ENUM_CONCURRENCY_MODE cMode = AllowSimultaneousOpposite ? CONCURRENCY_PORTFOLIO_CAP : CONCURRENCY_DIR_RESTRICTED;
   g_portfolioRisk.Init(cMode, MaxOpenGroups, MaxOpenGroups, 0,
                        EnablePortfolioOpenRiskCap, MaxPortfolioOpenRiskMoney,
                        false, 0.0,
                        EnableMaxDailyLoss, MaxDailyLossMoney,
                        EnableMaxAccountDrawdown, MaxAccountDrawdownMoney,
                        EnableSharedCrossEARiskCap, MaxSharedAccountOpenRiskMoney);

   g_paperEngine.Init(_Symbol, MagicNumber, CommissionPerLotRoundTrip, 1);
   g_brokerEngine.Init(_Symbol, MagicNumber, AllowRealAccountExecution,
                       BrokerDeviationPoints, MaxOrderRetryAttempts, 100,
                       MinFreeMarginReserveMoney, MinFreeMarginReservePct, 1, RequireDemoAccountOnly);

   g_exec = (ExecutionMode == EXEC_BROKER_ORDERS) ? (IExecutionEngine*)GetPointer(g_brokerEngine)
                                                  : (IExecutionEngine*)GetPointer(g_paperEngine);

   g_groups.Init(MaximumConsecutiveLosses, 1, 0, false);
   g_perf.Reset();
   g_txMgr.Init(_Symbol, MagicNumber);
   g_recovery.Init(_Symbol, MagicNumber);

   g_csv.Init("VWAP9EMA", _Symbol, g_cfg.timeframe, MagicNumber, g_cfg.expTag, g_isTester, "XAUUSD_Phase5");
   g_persist.Init(g_csv.GetFolder());

   long acctTradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(ExecutionMode == EXEC_BROKER_ORDERS)
     {
      SAccountSafetyResult initSafety;
      if(!CAccountSafetyGuard::ValidateLiveEnvironment(_Symbol, ExecutionMode, AllowRealAccountExecution, initSafety, RequireDemoAccountOnly))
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

   g_dashboard.Init(ChartID(), _Symbol, g_cfg.timeframe,
                    "XAUUSD VWAP+9EMA PHASE 5", g_cfg.expTag,
                    ExecutionMode, acctTradeMode, MagicNumber,
                    (!g_isTester || g_isVisualTester));
   g_ctrlBridge.Init(_Symbol, MagicNumber, "vwap", RemoteMinLotSize, RemoteMaxLotSize, 4, 0, 0.25, 5.00);
   g_notify.Init("VWAP9", MagicNumber, EnablePushNotifications, g_isTester, 2);
   if(!g_isTester && EnableRemoteControlBridge)
      EventSetTimer(MathMax(1, RemoteControlPollSeconds));
   if(g_safetyBlocked)
      g_notify.SendAlert("SAFETY_BLOCK", g_safetyBlockMsg, true);
   else
      g_notify.SendAlert("INIT", "Started " + ExecutionModeToString(ExecutionMode) + " | Trading=" + (g_rtEnableTrading ? "ON" : "OFF"));
   g_csv.LogEvent("INIT", 0, "Phase 5 VWAP+9EMA EA initialized | Preset=" + IntegerToString((int)g_rtStrategyPreset) +
                  " Mode=" + ExecutionModeToString(ExecutionMode) +
                  " DemoOnly=" + (RequireDemoAccountOnly ? "1" : "0") +
                  " ResetHour=" + IntegerToString(g_cfg.vwapResetHour));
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

   SPerformanceStats st;
   g_perf.GetStats(st);
   g_portfolioRisk.OnNewTickOrDay(tick.time, st.totalRealizedNetPL);

   SManagedTrade closedTrades[];
   g_exec.ProcessTick(tick, g_riskMgr, closedTrades);
   int closedCount = ArraySize(closedTrades);
   for(int i = 0; i < closedCount; i++)
      OnManagedTradeClosed(closedTrades[i]);

   if(closedCount > 0)
      SavePersistentState();

   if(closedCount > 0 || g_exec.GetOpenTradeCount() > 0)
      g_perf.UpdateEquityDrawdown(g_exec.GetTotalFloatingPL());

   CheckPendingPullback(tick);

   SVWAP9EMASignal sig;
   bool hasSig = g_signal.Evaluate(sig);
   if(sig.validData && sig.isNewBar)
     {
      g_lastEMA9 = sig.ema9Latest;
      g_lastVWAP = sig.vwapLatest;
      if(hasSig)
         HandleVWAPSignal(sig, tick);
      else
         SavePersistentState();
     }

   if(EnableRemoteControlBridge && !g_isTester && (TimeLocal() - g_lastStatusPublish) >= MathMax(1, RemoteControlPollSeconds))
      PublishRemoteStatus();

   RefreshDashboard();
  }

//+------------------------------------------------------------------+
double OnTester(void)
  {
   g_csv.FlushAll();
   SPerformanceStats st;
   g_perf.GetStats(st);

   int closedGroups = st.winningOpportunities + st.losingOpportunities + st.breakevenOpportunities;
   double wr = (closedGroups > 0) ? ((double)st.winningOpportunities / (double)closedGroups * 100.0) : 0.0;
   double diff = st.totalRealizedNetPL - g_perf.GetReconciledGroupNetPL();

   Print("========== XAUUSD VWAP+9EMA PHASE 4 [" + ExperimentID + " | " + ExecutionModeToString(ExecutionMode) + "] ==========");
   Print("Signals Total/Acc/Rej:       ", st.totalOpportunities, "/", st.acceptedOpportunities, "/", st.rejectedOpportunities);
   Print("Groups Win/Loss/BE/Pending:  ", st.winningOpportunities, "/", st.losingOpportunities, "/",
         st.breakevenOpportunities, "/", g_groups.GetPendingGroupCount(), " | WinRate=", DoubleToString(wr, 2), "%");
   Print("Trades Closed/Open:          ", st.closedSimulatedPositions, "/", ((g_exec != NULL) ? g_exec.GetOpenTradeCount() : 0));
   Print("Total Net P/L (Trades/Grps): ", DoubleToString(st.totalRealizedNetPL, 2), " / ", DoubleToString(g_perf.GetReconciledGroupNetPL(), 2),
         " | Diff=", DoubleToString(diff, 4));
   Print("Max Floating DD (Money):     ", DoubleToString(st.maxDrawdownMoney, 2));
   Print("============================================================================");

   return st.totalRealizedNetPL;
  }
//+------------------------------------------------------------------+
