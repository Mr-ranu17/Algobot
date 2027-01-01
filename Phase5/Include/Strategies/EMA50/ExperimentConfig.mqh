//+------------------------------------------------------------------+
//|                                             ExperimentConfig.mqh |
//|                     XAUUSD EMA50 Strategy Module - Phase 4.3     |
//|   Exact Phase 3 presets (1..12 + Custom 0) preserved verbatim    |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_EMA50_EXPERIMENT_CONFIG_MQH__
#define __P4_EMA50_EXPERIMENT_CONFIG_MQH__

#include "PullbackEntry.mqh"
#include "..\..\Risk\PortfolioRiskManager.mqh"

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

//+------------------------------------------------------------------+
//| Exact verbatim Phase 3 preset resolution helper                  |
//+------------------------------------------------------------------+
void ApplyEMA50PresetOverrides(const ENUM_P3_EXPERIMENT_PRESET preset, SExperimentConfig &cfg)
  {
   if(preset >= P3_PRESET_SCALP_A35_B15 && preset <= P3_PRESET_SCALP_R090)
     {
      cfg.timeframe                 = PERIOD_M5;
      cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      cfg.riskRewardRatio           = 0.75;
      cfg.dynamicBufferPct          = 5.0;
      cfg.enableBodyRatio           = true;
      cfg.minBodyToRangeRatio       = 0.50;
      cfg.enableNormRangeFilter     = true;
      cfg.minRangeATRMult           = 1.00;
      cfg.maxRangeATRMult           = 0.0;
      cfg.enableATRPercentileFilter = true;
      cfg.atrPercentileWindow       = 500;
      cfg.minATRPercentilePct       = 35.0;
      cfg.maxATRPercentilePct       = 100.0;
      cfg.enableEMASlopeFilter      = true;
      cfg.emaSlopeLookback          = 10;
      cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      cfg.pullbackMode              = PB_DISABLED;

      if(preset == P3_PRESET_SCALP_A35_B15)
        {
         cfg.experimentId     = "A35-B15-075";
         cfg.dynamicBufferPct = 15.0;
        }
      else if(preset == P3_PRESET_SCALP_R125)
        {
         cfg.experimentId    = "A35-R125-075";
         cfg.minRangeATRMult = 1.25;
        }
      else if(preset == P3_PRESET_SCALP_R125_B15)
        {
         cfg.experimentId     = "A35-R125B15-075";
         cfg.minRangeATRMult  = 1.25;
         cfg.dynamicBufferPct = 15.0;
        }
      else if(preset == P3_PRESET_SCALP_RR090)
        {
         cfg.experimentId    = "A35-RR090";
         cfg.riskRewardRatio = 0.90;
        }
      else if(preset == P3_PRESET_BALANCED_RR15)
        {
         cfg.experimentId    = "A35-RR150";
         cfg.riskRewardRatio = 1.50;
        }
      else if(preset == P3_PRESET_R125_RR15)
        {
         cfg.experimentId    = "A35-R125-150";
         cfg.minRangeATRMult = 1.25;
         cfg.riskRewardRatio = 1.50;
        }
      else if(preset == P3_PRESET_SCALP_A35)
        {
         cfg.experimentId    = "SCLP-A35";
        }
      else if(preset == P3_PRESET_SCALP_A25)
        {
         cfg.experimentId        = "SCLP-A25";
         cfg.minATRPercentilePct = 25.0;
        }
      else if(preset == P3_PRESET_SCALP_R100)
        {
         cfg.experimentId        = "SCLP-R100";
         cfg.minATRPercentilePct = 50.0;
        }
      else // P3_PRESET_SCALP_R090
        {
         cfg.experimentId        = "SCLP-R090";
         cfg.minRangeATRMult     = 0.90;
         cfg.minATRPercentilePct = 50.0;
        }
     }
   else if(preset == P3_PRESET_CLASSIC_RR30)
     {
      cfg.experimentId              = "P3-NOPB-BODY";
      cfg.timeframe                 = PERIOD_M5;
      cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      cfg.riskRewardRatio           = 3.0;
      cfg.dynamicBufferPct          = 5.0;
      cfg.enableBodyRatio           = true;
      cfg.minBodyToRangeRatio       = 0.50;
      cfg.enableNormRangeFilter     = false;
      cfg.enableATRPercentileFilter = false;
      cfg.enableEMASlopeFilter      = false;
      cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      cfg.pullbackMode              = PB_DISABLED;
     }
   else if(preset == P3_PRESET_M15_SWING_PB)
     {
      cfg.experimentId              = "P3-E-M15";
      cfg.timeframe                 = PERIOD_M15;
      cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
      cfg.riskRewardRatio           = 3.0;
      cfg.dynamicBufferPct          = 5.0;
      cfg.enableBodyRatio           = true;
      cfg.minBodyToRangeRatio       = 0.50;
      cfg.enableNormRangeFilter     = false;
      cfg.enableATRPercentileFilter = false;
      cfg.enableEMASlopeFilter      = false;
      cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
      cfg.pullbackMode              = PB_RETRACE_PCT_OF_RISK;
      cfg.pullbackRetracePct        = 25.0;
      cfg.pullbackExpiryBars        = 3;
     }
  }

#endif // __P4_EMA50_EXPERIMENT_CONFIG_MQH__
//+------------------------------------------------------------------+
