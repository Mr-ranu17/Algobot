//+------------------------------------------------------------------+
//|                                               TestPhase4Core.mq5 |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Compiles & unit-tests all shared Phase 4.2 core modules        |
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
#include "..\Include\Reporting\CSVLogger.mqh"
#include "..\Include\Reporting\Dashboard.mqh"

int g_pass = 0;
int g_fail = 0;

void AssertTrue(const string name, const bool cond, const string details = "")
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

//+------------------------------------------------------------------+
void RunPhase4CoreTests(void)
  {
   g_pass = 0;
   g_fail = 0;

   //--- 1. AccountSafetyGuard: Paper mode always approved; Broker blocks Real lock & Netting
   SAccountSafetyResult s;
   AssertTrue("Safety_PaperOnRealNetting",
              CAccountSafetyGuard::EvaluatePolicy(EXEC_PAPER_TRADING, false,
                                                  ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_TRADE_MODE_REAL,
                                                  false, false, false, false, SYMBOL_TRADE_MODE_DISABLED, s) && s.approved);

   AssertTrue("Safety_BrokerRealLockedRejected",
              !CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                   ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_REAL,
                                                   true, true, true, true, SYMBOL_TRADE_MODE_FULL, s) &&
              StringFind(s.rejectReason, "AllowRealAccountExecution=false") >= 0,
              s.rejectReason);

   AssertTrue("Safety_BrokerRealUnlockedApproved",
              CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, true,
                                                  ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_REAL,
                                                  true, true, true, true, SYMBOL_TRADE_MODE_FULL, s) && s.approved);

   AssertTrue("Safety_BrokerNettingRejected",
              !CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                   ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_TRADE_MODE_DEMO,
                                                   true, true, true, true, SYMBOL_TRADE_MODE_FULL, s) &&
              StringFind(s.rejectReason, "RETAIL_NETTING") >= 0,
              s.rejectReason);

   AssertTrue("Safety_BrokerExchangeRejected",
              !CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                   ACCOUNT_MARGIN_MODE_EXCHANGE, ACCOUNT_TRADE_MODE_DEMO,
                                                   true, true, true, true, SYMBOL_TRADE_MODE_FULL, s) && !s.approved);

   AssertTrue("Safety_BrokerDemoHedgeApproved",
              CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                  ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_DEMO,
                                                  true, true, true, true, SYMBOL_TRADE_MODE_FULL, s) && s.approved);

   //--- 2. MarginManager: Insufficient free margin & reserve breach rejection
   CMarginManager marginMgr;
   marginMgr.Init(_Symbol, 50.0, 10.0);
   SMarginCheckResult mr;
   AssertTrue("Margin_ExceedsFreeRejected",
              !marginMgr.EvaluateMarginBudget(600.0, 500.0, 1000.0, mr) && !mr.approved);
   AssertTrue("Margin_BreachesReserveRejected",
              !marginMgr.EvaluateMarginBudget(420.0, 500.0, 1000.0, mr) && !mr.approved); // reserve=100, proj=80 < 100
   AssertTrue("Margin_WithinBudgetApproved",
              marginMgr.EvaluateMarginBudget(100.0, 500.0, 1000.0, mr) && mr.approved);

   //--- 3. StopLevelValidator: Side, STOPS_LEVEL, FREEZE_LEVEL
   SStopValidationResult stRes;
   AssertTrue("Stops_BuySLAboveBidRejected",
              !CStopLevelValidator::ValidateAgainstSpec(SIGNAL_BUY, 3600.00, 3600.20, 3600.10, 3605.00,
                                                        0.01, 0.01, 2, 10, 0, true, stRes));
   AssertTrue("Stops_BuyInsideStopsLevelRejected",
              !CStopLevelValidator::ValidateAgainstSpec(SIGNAL_BUY, 3600.00, 3600.20, 3599.80, 3605.00,
                                                        0.01, 0.01, 2, 30, 0, true, stRes)); // dist=0.20 < 0.30
   AssertTrue("Stops_BuyInsideFreezeLevelRejected",
              !CStopLevelValidator::ValidateAgainstSpec(SIGNAL_BUY, 3600.00, 3600.20, 3599.50, 3600.25,
                                                        0.01, 0.01, 2, 10, 40, true, stRes)); // tpDist=0.25 < 0.40 freeze
   AssertTrue("Stops_BuyValidApproved",
              CStopLevelValidator::ValidateAgainstSpec(SIGNAL_BUY, 3600.00, 3600.20, 3598.50, 3604.50,
                                                       0.01, 0.01, 2, 20, 20, true, stRes) && stRes.approved);

   //--- 4. RiskManager volume spec (MIN / STEP / SYMBOL_VOLUME_LIMIT, no silent bump)
   double normLot = 0.0; string lotErr = "";
   AssertTrue("Vol_BelowMinRejectedNoBump",
              !CRiskManager::ValidateVolumeSpec(0.005, 0.01, 100.0, 0.01, 0.50, 0.0, 3, normLot, lotErr));
   AssertTrue("Vol_BadStepRejected",
              !CRiskManager::ValidateVolumeSpec(0.015, 0.01, 100.0, 0.01, 0.50, 0.0, 3, normLot, lotErr));
   AssertTrue("Vol_ExceedsLimitRejected",
              !CRiskManager::ValidateVolumeSpec(0.10, 0.01, 100.0, 0.01, 0.50, 0.30, 3, normLot, lotErr)); // 0.30 + 0.30 = 0.60 > 0.50
   AssertTrue("Vol_ValidApproved",
              CRiskManager::ValidateVolumeSpec(0.01, 0.01, 100.0, 0.01, 0.50, 0.10, 3, normLot, lotErr) &&
              MathAbs(normLot - 0.01) < 1e-9);

   //--- 5. OrderMetadata namespaces & comment roundtrip
   string cmt = BuildGroupOrderComment("G", 123, 2); // 0-based index 2 -> T3
   string pfx = ""; long gid = 0; int tidx = -1;
   AssertTrue("Meta_CommentRoundtrip",
              cmt == "G123_T3" && ParseGroupOrderComment(cmt, pfx, gid, tidx) &&
              pfx == "G" && gid == 123 && tidx == 2);
   AssertTrue("Meta_ManagedMagicRange",
              IsManagedMagicNumber(P4_MAGIC_EMA50_DEFAULT) &&
              IsManagedMagicNumber(P4_MAGIC_SCALPING_DEFAULT) &&
              IsManagedMagicNumber(P4_MAGIC_VWAP9EMA_DEFAULT) &&
              !IsManagedMagicNumber(999999));

   //--- 6. PersistenceManager v4 + PaperExecutionEngine + TradeGroupManager + PortfolioRiskManager
   CRiskManager riskMgr;
   riskMgr.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, false);

   CPaperExecutionEngine paper;
   paper.Init(_Symbol, P4_MAGIC_EMA50_DEFAULT, 7.0, 1);

   CTradeGroupManager groups;
   groups.Init(3, 1, 0, false);

   CPerformanceTracker perf;
   CPortfolioRiskManager portfolio;
   portfolio.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, false, 100.0, false, 50.0, true, 150.0, false, 500.0);
   portfolio.OnNewTickOrDay((datetime)1798000000, 123.45);

   double lots[3]  = {0.01, 0.01, 0.01};
   double ents[3]  = {3600.00, 3600.00, 3600.00};
   double tps[3]   = {3603.00, 3603.00, 3603.00};
   string cmts[3]  = {"G1_T1", "G1_T2", "G1_T3"};
   SExecutionGroupResult execRes;
   long createdIds[];
   string execErr = "";
   long oppId = groups.AllocateOpportunityId();
   AssertTrue("Paper_OpenGroup3",
              paper.OpenGroup(oppId, SIGNAL_BUY, 3, lots, ents, 3599.00, tps,
                              (datetime)1798000060, 20.0, cmts, execRes, createdIds, execErr) &&
              execRes.allSucceeded && paper.GetOpenTradeCount() == 3);

   SOpportunityGroup gRec;
   ResetOpportunityGroup(gRec);
   gRec.opportunityId      = oppId;
   gRec.magicNumber        = P4_MAGIC_EMA50_DEFAULT;
   gRec.executionMode      = EXEC_PAPER_TRADING;
   gRec.direction          = SIGNAL_BUY;
   gRec.expectedTradeCount = 3;
   gRec.stopLoss           = 3599.00;
   for(int i = 0; i < 3; i++)
     {
      gRec.tradeIds[i]    = createdIds[i];
      gRec.entryPrices[i] = ents[i];
      gRec.takeProfits[i] = tps[i];
      gRec.lotSizes[i]    = lots[i];
     }
   groups.RegisterActiveGroup(gRec);

   CPersistenceManager persist;
   FolderCreate("XAUUSD_Phase4\\TEST_CORE");
   persist.Init("XAUUSD_Phase4\\TEST_CORE");
   AssertTrue("Persist_SaveV4",
              persist.SaveState(paper, groups, perf, portfolio, P4_MAGIC_EMA50_DEFAULT, (datetime)1798000000));

   CPaperExecutionEngine paperLoaded;
   paperLoaded.Init(_Symbol, P4_MAGIC_EMA50_DEFAULT, 7.0, 1);
   CTradeGroupManager groupsLoaded;
   groupsLoaded.Init(3, 1, 0, false);
   CPerformanceTracker perfLoaded;
   CPortfolioRiskManager portLoaded;
   datetime loadedBar = 0;
   AssertTrue("Persist_LoadV4",
              persist.LoadState(paperLoaded, groupsLoaded, perfLoaded, portLoaded, loadedBar) &&
              paperLoaded.GetOpenTradeCount() == 3 &&
              groupsLoaded.GetPendingGroupCount() == 1 &&
              portLoaded.GetCurrentDayKey() == portfolio.GetCurrentDayKey() &&
              MathAbs(portLoaded.GetDayStartRealizedNetPL() - 123.45) < 1e-6 &&
              loadedBar == (datetime)1798000000);

   //--- Clean up test state file
   FileDelete("XAUUSD_Phase4\\TEST_CORE\\state.dat");

   PrintFormat("=== TestPhase4Core Summary: PASS=%d FAIL=%d ===", g_pass, g_fail);
  }

//+------------------------------------------------------------------+
int OnInit(void)
  {
   RunPhase4CoreTests();
   if(MQLInfoInteger(MQL_TESTER))
      ExpertRemove();
   return(INIT_SUCCEEDED);
  }

void OnTick(void) {}
double OnTester(void) { return (g_fail == 0) ? (double)g_pass : -(double)g_fail; }
//+------------------------------------------------------------------+
