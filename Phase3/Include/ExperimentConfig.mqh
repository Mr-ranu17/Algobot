//+------------------------------------------------------------------+
//|                                             ExperimentConfig.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   Experiment presets & structured configuration definitions      |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_EXPERIMENT_CONFIG_MQH__
#define __P3_EXPERIMENT_CONFIG_MQH__

#include "PullbackEntry.mqh"
#include "PortfolioRiskManager.mqh"

//+------------------------------------------------------------------+
enum ENUM_P3_EXPERIMENT_PRESET
  {
   P3_CUSTOM_INPUTS        = 0,  // 0.  Custom Manual Inputs (Use inputs below)
   P3_PRESET_SCALP_A35_B15 = 1,  // 1.  [Default] M5 Scalp A35-B15 (61% OOS WR, 75% Wk+, 15% Buf, 1:0.75)
   P3_PRESET_SCALP_R125    = 2,  // 2.  M5 Scalp R125 [High-PF] (60.4% WR, PF 1.55-1.63, R>=1.25xATR, 1:0.75)
   P3_PRESET_SCALP_R125_B15= 3,  // 3.  M5 Scalp R125-B15 [Low-DD] (59% WR, PF 1.44-1.57, MaxDD $307-$349)
   P3_PRESET_SCALP_RR090   = 4,  // 4.  M5 Scalp A35 [1:0.90 R:R] (54-56% WR, PF 1.36-1.39, +$2,564)
   P3_PRESET_BALANCED_RR15 = 5,  // 5.  M5 Balanced A35 [1:1.50 R:R] (42-43% WR, 1:1.50 TP, +$2,502)
   P3_PRESET_R125_RR15     = 6,  // 6.  M5 Balanced R125 [1:1.50 R:R] (43-44% WR, PF 1.32-1.36, +$2,259)
   P3_PRESET_SCALP_A35     = 7,  // 7.  M5 Scalp A35 [5% Buf] (59-60% WR, PF 1.41-1.45, +$2,565)
   P3_PRESET_SCALP_A25     = 8,  // 8.  M5 Scalp A25 [Most Trades] (59% WR, ATR>=25%, 661 Trades)
   P3_PRESET_SCALP_R100    = 9,  // 9.  M5 Scalp R100 [Strict 50% ATR] (58-60% WR, PF 1.48-1.50)
   P3_PRESET_SCALP_R090    = 10, // 10. M5 Scalp R090 [Low-Streak<=5] (ATR>=50%, R>=0.90)
   P3_PRESET_CLASSIC_RR30  = 11, // 11. M5 Classic 1:3 Runner (Body>=0.50, No PB)
   P3_PRESET_M15_SWING_PB  = 12  // 12. M15 Swing Pullback (Body>=0.50 + 25% PB, 1:3 R:R)
  };

//+------------------------------------------------------------------+
struct SExperimentConfig
  {
   string                experimentId;
   ENUM_TIMEFRAMES       timeframe;
   int                   emaPeriod;
   double                lotSizePerTrade;
   int                   tradesPerOpportunity;
   ENUM_SL_MODE          slMode;
   double                fixedSLPriceDist;
   double                riskRewardRatio;
   double                dynamicBufferPct;
   bool                  enableBodyRatio;
   double                minBodyToRangeRatio;
   bool                  enableNormRangeFilter;
   double                minRangeATRMult;
   double                maxRangeATRMult;
   bool                  enableATRPercentileFilter;
   int                   atrPercentileWindow;
   double                minATRPercentilePct;
   double                maxATRPercentilePct;
   bool                  enableMaxSLRiskATR;
   double                maxSLRiskATRMult;
   bool                  enableEMASlopeFilter;
   int                   emaSlopeLookback;
   bool                  enableM15Filter;
   bool                  enableH1Filter;
   int                   entrySignalMode;
   int                   pbTrendBars;
   double                pbTouchATRMult;
   bool                  pbRequireReject;
   ENUM_PULLBACK_MODE    pullbackMode;
   double                pullbackRetracePct;
   int                   pullbackExpiryBars;
   ENUM_CONCURRENCY_MODE concurrencyMode;
   int                   maxSimultaneousGroups;
   int                   maxSameDirGroups;
   int                   maxOppositeDirGroups;
   bool                  enablePortfolioRiskCap;
   double                maxPortfolioOpenRiskMoney;
   bool                  enableMaxSpreadFilter;
   double                maxAllowedSpreadPoints;
   double                commissionPerLotRT;
   double                slippagePointsPerSide;
   bool                  simulateSwap;
  };

#endif // __P3_EXPERIMENT_CONFIG_MQH__
//+------------------------------------------------------------------+
