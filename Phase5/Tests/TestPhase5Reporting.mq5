//+------------------------------------------------------------------+
//|                                          TestPhase5Reporting.mq5 |
//|           Phase 5 Automated CSV Audit, Quantiles & P/L Parity    |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property strict

#include "..\Include\Reporting\CSVLogger.mqh"
#include "..\Include\Reporting\PerformanceTracker.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5Reporting][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Reporting," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_reporting.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   //--- RPT1: Verify XAUUSD_Phase5 folder isolation (never overwrites XAUUSD_Phase4)
   CCSVLogger logger;
   bool initOk = logger.Init("TEST_REPORTING", _Symbol, PERIOD_M5, 419901, "P5-RPT-TEST", true, "XAUUSD_Phase5");
   string folder = logger.GetFolder();
   AssertTrue("RPT1", "CSVLogger routes all Phase 5 logs under XAUUSD_Phase5 namespace",
              initOk && StringFind(folder, "XAUUSD_Phase5\\") == 0, folder);

   //--- RPT2: Verify execution_quality.csv + trades.csv + opportunities.csv write cleanly
   SExecutionTradeFill fill; ZeroMemory(fill);
   fill.success = true; fill.tradeIndexInGroup = 0; fill.requestedLot = 0.01; fill.filledLot = 0.01;
   fill.requestedPrice = 3600.00; fill.fillPrice = 3600.03; fill.spreadPoints = 23.0;
   fill.signedSlippagePoints = -3.0; fill.absSlippagePoints = 3.0; fill.slippagePriceUnits = 0.03;
   fill.signalToSubmitMs = 0.20; fill.submitToResponseMs = 9.50; fill.totalLatencyMs = 9.70;
   fill.retcode = TRADE_RETCODE_DONE; fill.retcodeDesc = "Done";
   bool loggedExec = logger.LogExecutionQuality(419901, 1, SIGNAL_BUY, TimeCurrent(), TimeCurrent(), fill);
   AssertTrue("RPT2", "LogExecutionQuality writes row without error", loggedExec);

   //--- RPT3: Slippage quantile distribution math check (10 samples: 1..10 pts)
   CPerformanceTracker perf;
   perf.Reset();
   for(int i = 1; i <= 10; i++)
     {
      SExecutionTradeFill s; ZeroMemory(s);
      s.success = true; s.absSlippagePoints = (double)i;
      s.signedSlippagePoints = (i % 2 == 0) ? (double)i : -(double)i;
      s.totalLatencyMs = 10.0;
      perf.RecordExecutionFill(s, TimeCurrent());
     }
   SExecutionSummary es;
   perf.GetExecutionSummary(es);
   // Median of [1..10] = 5.5, P90 = 9.1, P95 = 9.55, Max = 10.0
   AssertTrue("RPT3", "Quantile stats (Median=5.5, P90=9.1, P95=9.55, Max=10.0) reconcile accurately",
              MathAbs(es.medianAbsSlippagePts - 5.5) < 0.01 &&
              MathAbs(es.p90AbsSlippagePts - 9.1) < 0.01 &&
              MathAbs(es.p95AbsSlippagePts - 9.55) < 0.01 &&
              MathAbs(es.maxAbsSlippagePts - 10.0) < 0.01,
              "Med=" + DoubleToString(es.medianAbsSlippagePts, 2) + " P95=" + DoubleToString(es.p95AbsSlippagePts, 2));

   //--- RPT4: Group Net P/L vs Individual Trade Net P/L reconciliation parity
   CTradeGroupManager tg; tg.Init(3, 1, 0, false);
   SOpportunityGroup grp; ResetOpportunityGroup(grp);
   grp.opportunityId = 1; grp.magicNumber = 419901; grp.direction = SIGNAL_BUY; grp.expectedTradeCount = 3;
   tg.RegisterActiveGroup(grp);

   double sumTrNet = 0.0;
   for(int k = 0; k < 3; k++)
     {
      SManagedTrade tr; ResetManagedTrade(tr);
      tr.tradeId = k + 1; tr.groupId = 1; tr.tradeIndexInGroup = k; tr.magicNumber = 419901;
      tr.grossPL = 7.50; tr.commission = 0.07; tr.swap = -0.03;
      tr.netPL = tr.grossPL - tr.commission + tr.swap;
      sumTrNet += tr.netPL;
      perf.RecordTradeClosed(tr);
      logger.LogClosedTrade(tr);

      SOpportunityGroup fg; bool fin = false, trig = false;
      tg.OnTradeClosed(tr, fg, fin, trig);
      if(fin)
        {
         perf.RecordGroupFinalized(fg);
         logger.LogOpportunity(fg);
        }
     }

   SPerformanceStats ps; perf.GetStats(ps);
   double diff = MathAbs(ps.totalRealizedNetPL - perf.GetReconciledGroupNetPL());
   AssertTrue("RPT4", "Group Net P/L reconciles identically with Trade Net P/L sum (diff=0.00)",
              diff < 1e-6 && MathAbs(ps.totalRealizedNetPL - sumTrNet) < 1e-6,
              "Diff=" + DoubleToString(diff, 6));

   logger.FlushAll();
   logger.CloseAll();
   Print("[TestPhase5Reporting] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   if(g_csvH != INVALID_HANDLE) { FileFlush(g_csvH); FileClose(g_csvH); g_csvH = INVALID_HANDLE; }
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   TesterStop();
  }
//+------------------------------------------------------------------+
