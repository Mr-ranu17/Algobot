//+------------------------------------------------------------------+
//|                                     TestPhase4_4Integration.mq5  |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.4   |
//|   Verifies all 12 EMA50 presets + Custom 0, live broker checks,  |
//|   circuit breaker, daily loss halt, portfolio/cross-EA caps,     |
//|   partial fills & restart recovery invariants.                   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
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
#include "..\Include\Strategies\EMA50\ExperimentConfig.mqh"

int g_pass = 0;
int g_fail = 0;

void Check(const string name, const bool cond, const string details = "")
  {
   if(cond)
     {
      g_pass++;
      Print("[PASS] ", name);
     }
   else
     {
      g_fail++;
      Print("[FAIL] ", name, (details != "" ? " -> " + details : ""));
     }
  }

void InitDefaultCfg(SExperimentConfig &cfg)
  {
   cfg.experimentId              = "CUSTOM";
   cfg.timeframe                 = PERIOD_M5;
   cfg.emaPeriod                 = 50;
   cfg.lotSizePerTrade           = 0.01;
   cfg.tradesPerOpportunity      = 3;
   cfg.slMode                    = SL_DYNAMIC_CANDLE_BUFFER;
   cfg.fixedSLPriceDist          = 1.00;
   cfg.riskRewardRatio           = 3.0;
   cfg.dynamicBufferPct          = 5.0;
   cfg.enableBodyRatio           = true;
   cfg.minBodyToRangeRatio       = 0.50;
   cfg.enableNormRangeFilter     = false;
   cfg.minRangeATRMult           = 0.50;
   cfg.maxRangeATRMult           = 2.50;
   cfg.enableATRPercentileFilter = false;
   cfg.atrPercentileWindow       = 500;
   cfg.minATRPercentilePct       = 50.0;
   cfg.maxATRPercentilePct       = 100.0;
   cfg.enableMaxSLRiskATR        = false;
   cfg.maxSLRiskATRMult          = 2.50;
   cfg.enableEMASlopeFilter      = false;
   cfg.emaSlopeLookback          = 10;
   cfg.enableM15Filter           = false;
   cfg.enableH1Filter            = false;
   cfg.entrySignalMode           = (int)ENTRY_SIGNAL_CROSSOVER;
   cfg.pbTrendBars               = 5;
   cfg.pbTouchATRMult            = 0.0;
   cfg.pbRequireReject           = true;
   cfg.pullbackMode              = PB_RETRACE_PCT_OF_RISK;
   cfg.pullbackRetracePct        = 25.0;
   cfg.pullbackExpiryBars        = 3;
   cfg.concurrencyMode           = CONCURRENCY_PORTFOLIO_CAP;
   cfg.maxSimultaneousGroups     = 3;
   cfg.maxSameDirGroups          = 1;
   cfg.maxOppositeDirGroups      = 1;
   cfg.enablePortfolioRiskCap    = false;
   cfg.maxPortfolioOpenRiskMoney = 100.0;
   cfg.enableMaxSpreadFilter     = false;
   cfg.maxAllowedSpreadPoints    = 50.0;
   cfg.commissionPerLotRT        = 7.0;
   cfg.slippagePointsPerSide     = 0.0;
   cfg.simulateSwap              = true;
  }

//+------------------------------------------------------------------+
void RunAllTests(void)
  {
   g_pass = 0;
   g_fail = 0;

   //--- 1. Verify ALL 12 Presets + Custom 0 preserve exact Phase 3 definitions
   SExperimentConfig cfg;

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_CUSTOM_INPUTS, cfg);
   Check("Preset0_CustomUnchanged",
         cfg.experimentId == "CUSTOM" && MathAbs(cfg.riskRewardRatio - 3.0) < 1e-6 &&
         cfg.pullbackMode == PB_RETRACE_PCT_OF_RISK);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_A35_B15, cfg);
   Check("Preset1_A35_B15",
         cfg.experimentId == "A35-B15-075" && cfg.timeframe == PERIOD_M5 &&
         MathAbs(cfg.riskRewardRatio - 0.75) < 1e-6 && MathAbs(cfg.dynamicBufferPct - 15.0) < 1e-6 &&
         MathAbs(cfg.minRangeATRMult - 1.00) < 1e-6 && MathAbs(cfg.minATRPercentilePct - 35.0) < 1e-6 &&
         cfg.enableEMASlopeFilter && cfg.pullbackMode == PB_DISABLED);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_R125, cfg);
   Check("Preset2_R125",
         cfg.experimentId == "A35-R125-075" && MathAbs(cfg.minRangeATRMult - 1.25) < 1e-6 &&
         MathAbs(cfg.riskRewardRatio - 0.75) < 1e-6 && MathAbs(cfg.dynamicBufferPct - 5.0) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_R125_B15, cfg);
   Check("Preset3_R125_B15",
         cfg.experimentId == "A35-R125B15-075" && MathAbs(cfg.minRangeATRMult - 1.25) < 1e-6 &&
         MathAbs(cfg.dynamicBufferPct - 15.0) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_RR090, cfg);
   Check("Preset4_RR090",
         cfg.experimentId == "A35-RR090" && MathAbs(cfg.riskRewardRatio - 0.90) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_BALANCED_RR15, cfg);
   Check("Preset5_BalancedRR15",
         cfg.experimentId == "A35-RR150" && MathAbs(cfg.riskRewardRatio - 1.50) < 1e-6 &&
         MathAbs(cfg.minRangeATRMult - 1.00) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_R125_RR15, cfg);
   Check("Preset6_R125_RR15",
         cfg.experimentId == "A35-R125-150" && MathAbs(cfg.minRangeATRMult - 1.25) < 1e-6 &&
         MathAbs(cfg.riskRewardRatio - 1.50) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_A35, cfg);
   Check("Preset7_SclpA35",
         cfg.experimentId == "SCLP-A35" && MathAbs(cfg.dynamicBufferPct - 5.0) < 1e-6 &&
         MathAbs(cfg.minATRPercentilePct - 35.0) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_A25, cfg);
   Check("Preset8_SclpA25",
         cfg.experimentId == "SCLP-A25" && MathAbs(cfg.minATRPercentilePct - 25.0) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_R100, cfg);
   Check("Preset9_SclpR100",
         cfg.experimentId == "SCLP-R100" && MathAbs(cfg.minATRPercentilePct - 50.0) < 1e-6 &&
         MathAbs(cfg.minRangeATRMult - 1.00) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_SCALP_R090, cfg);
   Check("Preset10_SclpR090",
         cfg.experimentId == "SCLP-R090" && MathAbs(cfg.minRangeATRMult - 0.90) < 1e-6 &&
         MathAbs(cfg.minATRPercentilePct - 50.0) < 1e-6);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_CLASSIC_RR30, cfg);
   Check("Preset11_ClassicRR30",
         cfg.experimentId == "P3-NOPB-BODY" && cfg.timeframe == PERIOD_M5 &&
         MathAbs(cfg.riskRewardRatio - 3.0) < 1e-6 && cfg.pullbackMode == PB_DISABLED);

   InitDefaultCfg(cfg);
   ApplyEMA50PresetOverrides(P3_PRESET_M15_SWING_PB, cfg);
   Check("Preset12_M15SwingPB",
         cfg.experimentId == "P3-E-M15" && cfg.timeframe == PERIOD_M15 &&
         MathAbs(cfg.riskRewardRatio - 3.0) < 1e-6 && cfg.pullbackMode == PB_RETRACE_PCT_OF_RISK &&
         MathAbs(cfg.pullbackRetracePct - 25.0) < 1e-6 && cfg.pullbackExpiryBars == 3);

   //--- 2. Live symbol broker checks (OrderCalcMargin + ValidateLive + Volume)
   MqlTick tk;
   bool gotTick = SymbolInfoTick(_Symbol, tk);
   CMarginManager marginMgr;
   marginMgr.Init(_Symbol, 50.0, 10.0);
   SMarginCheckResult mr;
   double askPx = gotTick ? tk.ask : 3600.0;
   Check("Live_OrderCalcMarginUniform3Trades",
         marginMgr.CheckUniformBatchMargin(SIGNAL_BUY, 0.01, 3, askPx, mr) &&
         mr.approved && mr.requiredBatchMargin > 0.0,
         mr.rejectReason);

   marginMgr.Init(_Symbol, 100000.0, 10.0);
   Check("Live_MarginReserveBlockVerified",
         !marginMgr.CheckUniformBatchMargin(SIGNAL_BUY, 0.01, 3, askPx, mr) && !mr.approved);

   if(gotTick && tk.bid > 0.0 && tk.ask > 0.0)
     {
      SStopValidationResult stopLive;
      Check("Live_StopLevelValidatorBuyValid",
            CStopLevelValidator::ValidateLive(_Symbol, SIGNAL_BUY, tk.bid - 5.0, tk.bid + 10.0, true, stopLive) &&
            stopLive.approved,
            stopLive.rejectReason);
      Check("Live_StopLevelValidatorInvalidSideRejected",
            !CStopLevelValidator::ValidateLive(_Symbol, SIGNAL_BUY, tk.ask + 1.0, tk.bid + 10.0, true, stopLive));
     }

   //--- 3. Circuit Breaker + Manual Reset + Portfolio Risk + Daily Loss Halt across Persistence v4
   CRiskManager riskMgr;
   riskMgr.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, false);

   CPaperExecutionEngine paper;
   paper.Init(_Symbol, P4_MAGIC_EMA50_DEFAULT, 7.0, 1);

   CTradeGroupManager groups;
   groups.Init(3, 1, 0, false);

   CPerformanceTracker perf;
   CPortfolioRiskManager portfolio;
   portfolio.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, true, 50.0, false, 75.0, true, 25.0, true, 200.0);
   portfolio.OnNewTickOrDay((datetime)1798000000, 0.0);

   //--- Simulate 3 consecutive losing groups
   for(int g = 1; g <= 3; g++)
     {
      SOpportunityGroup grp;
      ResetOpportunityGroup(grp);
      grp.opportunityId      = groups.AllocateOpportunityId();
      grp.direction          = SIGNAL_BUY;
      grp.expectedTradeCount = 3;
      groups.RegisterActiveGroup(grp);

      for(int t = 0; t < 3; t++)
        {
         SManagedTrade closed;
         ResetManagedTrade(closed);
         closed.tradeId   = (g - 1) * 3 + t + 1;
         closed.groupId   = grp.opportunityId;
         closed.direction = SIGNAL_BUY;
         closed.lotSize   = 0.01;
         closed.grossPL   = -10.0;
         closed.commission= 0.07;
         closed.netPL     = -10.07;
         closed.closeTime = (datetime)(1798000100 + g * 60);

         SOpportunityGroup fin; bool didFin = false, stopTrig = false;
         groups.OnTradeClosed(closed, fin, didFin, stopTrig);
         perf.RecordTradeClosed(closed);
         if(didFin) perf.RecordGroupFinalized(fin);
        }
     }

   Check("CircuitBreaker_StoppedAfter3ConsecLosses",
         groups.IsStoppedByLossLimit() && groups.GetConsecutiveLosingGroups() == 3);

   //--- Save & Reload Persistence -> verify Daily Loss halt survives restart!
   CPersistenceManager persist;
   FolderCreate("XAUUSD_Phase4\\TEST_4_4");
   persist.Init("XAUUSD_Phase4\\TEST_4_4");
   Check("PersistV4_SaveStoppedDailyLoss",
         persist.SaveState(paper, groups, perf, portfolio, P4_MAGIC_EMA50_DEFAULT, (datetime)1798000500));

   CPaperExecutionEngine paper2;
   paper2.Init(_Symbol, P4_MAGIC_EMA50_DEFAULT, 7.0, 1);
   CTradeGroupManager groups2;
   groups2.Init(3, 1, 0, false);
   CPerformanceTracker perf2;
   CPortfolioRiskManager port2;
   port2.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, true, 50.0, false, 75.0, true, 25.0, true, 200.0);
   datetime bar2 = 0;

   Check("PersistV4_LoadRestoresStopAndDailyBaseline",
         persist.LoadState(paper2, groups2, perf2, port2, bar2) &&
         groups2.IsStoppedByLossLimit() &&
         groups2.GetConsecutiveLosingGroups() == 3 &&
         port2.GetCurrentDayKey() == portfolio.GetCurrentDayKey());

   //--- Verify Manual Reset clears streak stop, while Daily Loss halt STILL blocks when realized P/L = -$90.63 <= -$25
   groups2.ManualResetStopState();
   SPerformanceStats st2;
   perf2.GetStats(st2);
   SPortfolioCheckResult pr2;
   bool allowedAfterDailyLoss = port2.EvaluatePortfolioEntry(SIGNAL_BUY, 10.0, groups2, paper2, riskMgr,
                                                            _Symbol, P4_MAGIC_EMA50_DEFAULT,
                                                            st2.totalRealizedNetPL, 0.0, st2.maxDrawdownMoney, pr2);
   Check("DailyLossHalt_BlocksEvenAfterManualReset",
         !groups2.IsStoppedByLossLimit() && !allowedAfterDailyLoss &&
         StringFind(pr2.rejectReason, "Daily loss limit reached") >= 0,
         pr2.rejectReason);

   //--- Verify Portfolio Open Risk cap blocks exceeding $50 limit
   CPortfolioRiskManager portCap;
   portCap.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, true, 50.0, false, 75.0, false, 0.0, false, 0.0);
   SPortfolioCheckResult prCap;
   bool overCapAllowed = portCap.EvaluatePortfolioEntry(SIGNAL_BUY, 55.0, groups2, paper2, riskMgr,
                                                        _Symbol, P4_MAGIC_EMA50_DEFAULT, 0.0, 0.0, 0.0, prCap);
   Check("PortfolioRiskCap_BlocksExcessRisk",
         !overCapAllowed && StringFind(prCap.rejectReason, "exceeds portfolio cap") >= 0,
         prCap.rejectReason);

   //--- 4. Partial execution group tracking (2 of 3 filled closes cleanly & updates streak)
   CTradeGroupManager partialGroups;
   partialGroups.Init(3, 1, 0, false);
   SOpportunityGroup pg;
   ResetOpportunityGroup(pg);
   pg.opportunityId       = 99;
   pg.direction           = SIGNAL_SELL;
   pg.expectedTradeCount  = 2; // 2 of 3 filled
   pg.partialFillDetected = true;
   partialGroups.RegisterActiveGroup(pg);

   SManagedTrade t1, t2;
   ResetManagedTrade(t1); t1.tradeId = 1; t1.groupId = 99; t1.grossPL = 15.0; t1.netPL = 14.93; t1.closeTime = (datetime)1798001000;
   ResetManagedTrade(t2); t2.tradeId = 2; t2.groupId = 99; t2.grossPL = 15.0; t2.netPL = 14.93; t2.closeTime = (datetime)1798001100;
   SOpportunityGroup finP; bool fin1 = false, fin2 = false, trig = false;
   partialGroups.OnTradeClosed(t1, finP, fin1, trig);
   partialGroups.OnTradeClosed(t2, finP, fin2, trig);
   Check("PartialExecution_FinalizesAfterActualFilledCount",
         !fin1 && fin2 && finP.resultClass == GROUP_WIN && MathAbs(finP.actualGroupNetPL - 29.86) < 1e-6);

   FileDelete("XAUUSD_Phase4\\TEST_4_4\\state.dat");

   PrintFormat("=== TestPhase4_4Integration Summary: PASS=%d FAIL=%d ===", g_pass, g_fail);
  }

//+------------------------------------------------------------------+
int OnInit(void)
  {
   RunAllTests();
   if(MQLInfoInteger(MQL_TESTER))
      ExpertRemove();
   return(INIT_SUCCEEDED);
  }

void OnTick(void) {}
double OnTester(void) { return (g_fail == 0) ? (double)g_pass : -(double)g_fail; }
//+------------------------------------------------------------------+
