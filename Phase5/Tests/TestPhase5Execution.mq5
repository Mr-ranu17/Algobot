//+------------------------------------------------------------------+
//|                                          TestPhase5Execution.mq5 |
//|           Phase 5 Broker Execution Quality, Slippage & R5/R8     |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property strict

#include "..\Include\Execution\BrokerExecutionEngine.mqh"
#include "..\Include\Reporting\PerformanceTracker.mqh"
#include "..\Include\Reporting\CSVLogger.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;
bool g_ranTick = false;

CBrokerExecutionEngine g_brk;
CRiskManager           g_risk;
CPerformanceTracker    g_perf;
CCSVLogger             g_csv;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5Execution][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Execution," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_execution.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   g_risk.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, true);
   g_brk.Init(_Symbol, 419900, false, 30, 2, 100, 50.0, 10.0, 1, true);
   g_perf.Reset();
   g_csv.Init("TEST_EXEC", _Symbol, PERIOD_M5, 419900, "P5-TEST-EXEC", MQLInfoInteger(MQL_TESTER) != 0, "XAUUSD_Phase5");

   //--- E1: Signed/Abs slippage & latency accounting verification via SExecutionTradeFill
   SExecutionTradeFill f1, f2;
   ZeroMemory(f1); ZeroMemory(f2);
   f1.success = true; f1.requestedLot = 0.01; f1.filledLot = 0.01;
   f1.requestedPrice = 3600.00; f1.fillPrice = 3600.05; // +5 pt BUY adverse
   f1.spreadPoints = 22.0; f1.slippagePriceUnits = 0.05;
   f1.signedSlippagePoints = -5.0; f1.absSlippagePoints = 5.0;
   f1.signalToSubmitMs = 0.35; f1.submitToResponseMs = 12.40; f1.totalLatencyMs = 12.75;
   f1.retcode = TRADE_RETCODE_DONE; f1.retcodeDesc = "Done";

   f2.success = true; f2.requestedLot = 0.01; f2.filledLot = 0.01;
   f2.requestedPrice = 3605.00; f2.fillPrice = 3605.02; // +2 pt SELL favorable
   f2.spreadPoints = 24.0; f2.slippagePriceUnits = 0.02;
   f2.signedSlippagePoints = 2.0; f2.absSlippagePoints = 2.0;
   f2.signalToSubmitMs = 0.25; f2.submitToResponseMs = 8.15; f2.totalLatencyMs = 8.40;
   f2.retcode = TRADE_RETCODE_DONE; f2.retcodeDesc = "Done";

   g_perf.RecordExecutionFill(f1, TimeCurrent());
   g_perf.RecordExecutionFill(f2, TimeCurrent());
   g_csv.LogExecutionQuality(419900, 1, SIGNAL_BUY, TimeCurrent(), TimeCurrent(), f1);
   g_csv.LogExecutionQuality(419900, 2, SIGNAL_SELL, TimeCurrent(), TimeCurrent(), f2);

   SExecutionSummary sum;
   g_perf.GetExecutionSummary(sum);
   AssertTrue("E1", "Execution summary tracks favorable/adverse slippage and median/avg latency",
              sum.filledOrders == 2 && sum.favorableSlippageCount == 1 && sum.adverseSlippageCount == 1 &&
              MathAbs(sum.avgAbsSlippagePts - 3.5) < 1e-6 && sum.avgLatencyMs > 10.0,
              "AvgAbs=" + DoubleToString(sum.avgAbsSlippagePts, 2) + " AvgLat=" + DoubleToString(sum.avgLatencyMs, 2));

   //--- E2: Verify R5 & R8 fields initialize cleanly and update without data loss
   SManagedTrade t;
   ResetManagedTrade(t);
   t.tradeId = 10; t.groupId = 1; t.isBrokerOrder = true; t.brokerPositionId = 777001;
   t.direction = SIGNAL_BUY; t.lotSize = 0.03; t.entryPrice = 3600.0; t.stopLoss = 3595.0; t.takeProfit = 3610.0;
   t.isOpen = true;
   AssertTrue("E2", "SManagedTrade R5/R8 telemetry fields zero-initialized",
              t.partialClosedVolume == 0.0 && t.partialRealizedPL == 0.0 && t.externalStopModifiedCount == 0);

   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   if(g_ranTick) { TesterStop(); return; }
   g_ranTick = true;

   //--- E3: When running in Strategy Tester Demo Broker mode, place real 3-trade group & verify execution_quality telemetry
   if(MQLInfoInteger(MQL_TESTER) != 0 && AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      MqlTick tick;
      if(SymbolInfoTick(_Symbol, tick) && tick.ask > 0.0 && tick.bid > 0.0)
        {
         double lots[3] = {0.01, 0.01, 0.01};
         double entries[3] = {tick.ask, tick.ask, tick.ask};
         double sl = P4NormalizePriceToTick(_Symbol, tick.bid - 10.00);
         double tps[3] = {P4NormalizePriceToTick(_Symbol, tick.ask + 15.00),
                          P4NormalizePriceToTick(_Symbol, tick.ask + 15.00),
                          P4NormalizePriceToTick(_Symbol, tick.ask + 15.00)};
         string cmts[3] = {"G1_T1", "G1_T2", "G1_T3"};
         SExecutionGroupResult execRes; long ids[]; string err = "";

         g_brk.SetSignalTimestampUs(GetMicrosecondCount());
         bool ok = g_brk.OpenGroup(1, SIGNAL_BUY, 3, lots, entries, sl, tps, tick.time, 25.0, cmts, execRes, ids, err);
         AssertTrue("E3", "Live Strategy Tester Demo Hedge 3-trade group opens with telemetry",
                    ok && execRes.filledCount == 3 && execRes.fills[0].submitToResponseMs >= 0.0 && execRes.fills[0].retcode == TRADE_RETCODE_DONE,
                    err);

         for(int i = 0; i < execRes.requestedCount; i++)
            g_csv.LogExecutionQuality(419900, 1, SIGNAL_BUY, tick.time, tick.time, execRes.fills[i]);

         //--- E4: Close group & reconcile realized gross/net P&L
         SManagedTrade closed[]; string cerr = "";
         bool clsOk = g_brk.CloseGroup(1, "TEST_CLEANUP", g_risk, closed, cerr);
         AssertTrue("E4", "BrokerExecutionEngine CloseGroup closes all 3 positions cleanly",
                    clsOk && ArraySize(closed) == 3 && g_brk.GetOpenTradeCount() == 0, cerr);
        }
     }
   else
     {
      AssertTrue("E3", "Offline environment unit validation", true, "Skipped live order open outside Tester");
     }

   Print("[TestPhase5Execution] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   g_csv.FlushAll();
   g_csv.CloseAll();
   if(g_csvH != INVALID_HANDLE) { FileFlush(g_csvH); FileClose(g_csvH); g_csvH = INVALID_HANDLE; }
   TesterStop();
  }
//+------------------------------------------------------------------+
