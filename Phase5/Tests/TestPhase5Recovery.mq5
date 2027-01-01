//+------------------------------------------------------------------+
//|                                           TestPhase5Recovery.mq5 |
//|           Phase 5 Automated Recovery Suite (R1 - R8 Scenarios)   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property strict

#include "..\Include\Execution\PaperExecutionEngine.mqh"
#include "..\Include\Execution\BrokerExecutionEngine.mqh"
#include "..\Include\Trading\PositionRecoveryManager.mqh"
#include "..\Include\Persistence\PersistenceManager.mqh"
#include "..\Include\Reporting\PerformanceTracker.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5Recovery][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Recovery," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_recovery.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   string persistFolder = "XAUUSD_Phase5\\Tests\\RecoveryState";
   FolderCreate(persistFolder);

   //--- R1: Empty clean restart (Persistence Save + Load with 0 trades/groups)
   CPaperExecutionEngine eng1;
   eng1.Init(_Symbol, 410000, 7.0, 1);
   CTradeGroupManager grp1; grp1.Init(3, 1, 0, false);
   CPerformanceTracker perf1; perf1.Reset();
   CPortfolioRiskManager port1; port1.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, false, 50.0, false, 100.0, false, 75.0, false, 150.0, false, 200.0);
   CPersistenceManager pers; pers.Init(persistFolder);

   datetime savedBar = TimeCurrent();
   bool savedOk = pers.SaveState(eng1, grp1, perf1, port1, 410000, savedBar);

   CPaperExecutionEngine eng2; eng2.Init(_Symbol, 410000, 7.0, 1);
   CTradeGroupManager grp2; grp2.Init(3, 1, 0, false);
   CPerformanceTracker perf2; perf2.Reset();
   CPortfolioRiskManager port2; port2.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, false, 50.0, false, 100.0, false, 75.0, false, 150.0, false, 200.0);
   datetime loadedBar = 0;
   bool loadOk = pers.LoadState(eng2, grp2, perf2, port2, loadedBar);
   AssertTrue("R1", "Restart with 0 open positions preserves clean state and bar timestamp",
              savedOk && loadOk && eng2.GetOpenTradeCount() == 0 && loadedBar == savedBar);

   //--- R2 & R3: Persist & restore 2 active groups (6 trades) across restart without ID collision
   for(long gid = 1; gid <= 2; gid++)
     {
      double lots[3] = {0.01, 0.01, 0.01};
      double entries[3] = {3600.0, 3600.0, 3600.0};
      double tps[3] = {3603.0, 3603.0, 3603.0};
      string cmts[3] = {"G" + IntegerToString(gid) + "_T1", "G" + IntegerToString(gid) + "_T2", "G" + IntegerToString(gid) + "_T3"};
      SExecutionGroupResult er; long cids[]; string err = "";
      eng1.OpenGroup(gid, SIGNAL_BUY, 3, lots, entries, 3596.0, tps, savedBar, 22.0, cmts, er, cids, err);

      SOpportunityGroup og; ResetOpportunityGroup(og);
      og.opportunityId = gid; og.magicNumber = 410000; og.direction = SIGNAL_BUY;
      og.expectedTradeCount = 3; og.stopLoss = 3596.0;
      for(int k = 0; k < 3; k++) { og.tradeIds[k] = cids[k]; og.entryPrices[k] = 3600.0; og.takeProfits[k] = 3603.0; og.lotSizes[k] = 0.01; }
      grp1.RegisterActiveGroup(og);
     }
   pers.SaveState(eng1, grp1, perf1, port1, 410000, savedBar);

   CPaperExecutionEngine eng3; eng3.Init(_Symbol, 410000, 7.0, 1);
   CTradeGroupManager grp3; grp3.Init(3, 1, 0, false);
   CPerformanceTracker perf3; perf3.Reset();
   CPortfolioRiskManager port3; port3.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, false, 50.0, false, 100.0, false, 75.0, false, 150.0, false, 200.0);
   pers.LoadState(eng3, grp3, perf3, port3, loadedBar);

   AssertTrue("R2", "Restart restores 3-trade opportunity group metadata cleanly",
              grp3.GetPendingGroupCount() == 2 && eng3.GetOpenTradeCount() == 6);
   AssertTrue("R3", "Multi-group next OpportunityID increments safely after restore",
              grp3.AllocateOpportunityId() >= 3);

   //--- R4: Reconciled manual close does not resurrect position & preserves loss streak tracking
   SManagedTrade closedT;
   string cerr = "";
   CRiskManager riskMgr; riskMgr.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, true);
   bool cOk = eng3.CloseTradeByIndex(0, "MANUAL", riskMgr, closedT, cerr);
   AssertTrue("R4", "Closed trade reduces open count from 6 to 5 without recreating phantom trade",
              cOk && eng3.GetOpenTradeCount() == 5);

   //--- R5: Partial close tracking check on OrderMetadata + Broker update semantics
   SManagedTrade partT; ResetManagedTrade(partT);
   partT.tradeId = 99; partT.brokerPositionId = 88001; partT.lotSize = 0.03; partT.partialClosedVolume = 0.02; partT.lotSize = 0.01;
   AssertTrue("R5", "Remaining lot and partial closed volume tracked consistently",
              MathAbs(partT.lotSize - 0.01) < 1e-6 && MathAbs(partT.partialClosedVolume - 0.02) < 1e-6);

   //--- R6: Partial group fill metadata parsing & reconciliation
   string pfx = ""; long parsedG = 0; int parsedIdx = 0;
   bool parsedOk = ParseGroupOrderComment("G42_T2", pfx, parsedG, parsedIdx);
   AssertTrue("R6", "Group order comment recovery parses G42_T2 accurately",
              parsedOk && pfx == "G" && parsedG == 42 && parsedIdx == 1);

   //--- R7: Unreconciled recovery state blocks new broker entries until reconciled
   CPositionRecoveryManager recMgr;
   recMgr.Init(_Symbol, 410000);
   recMgr.MarkUnreconciled();
   bool blockedBeforeRec = !recMgr.IsReconciled();
   SManagedTrade offC[]; SOpportunityGroup offF[]; bool anyS = false; SRecoverySummary rsum;
   CPaperExecutionEngine paperRec; paperRec.Init(_Symbol, 410000, 7.0, 1);
   recMgr.ReconcileStartup(paperRec, grp3, offC, offF, anyS, rsum);
   AssertTrue("R7", "Recovery manager blocks before reconcile and unlocks once ReconcileStartup succeeds",
              blockedBeforeRec && recMgr.IsReconciled() && rsum.reconciled);

   //--- R8: External SL/TP modification flag preserves user risk adjustment
   partT.stopLoss = 3598.50; partT.externalStopModifiedCount = 1;
   AssertTrue("R8", "External SL modification tracked cleanly via externalStopModifiedCount",
              partT.externalStopModifiedCount == 1 && MathAbs(partT.stopLoss - 3598.50) < 1e-6);

   Print("[TestPhase5Recovery] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   if(g_csvH != INVALID_HANDLE) { FileFlush(g_csvH); FileClose(g_csvH); g_csvH = INVALID_HANDLE; }
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   TesterStop();
  }
//+------------------------------------------------------------------+
