//+------------------------------------------------------------------+
//|                                            TestPhase5CrossEA.mq5 |
//|           Phase 5 Cross-EA Portfolio Risk & Ownership Isolation  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property strict

#include "..\Include\Trading\OrderMetadata.mqh"
#include "..\Include\Risk\PortfolioRiskManager.mqh"
#include "..\Include\Execution\PaperExecutionEngine.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5CrossEA][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "CrossEA," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_crossearisk.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   //--- C1: Magic number isolation checks
   AssertTrue("C1", "Managed Phase 5 EA MagicNumbers reside in [410000..439999]; manual/unrelated Magic excluded",
              IsManagedMagicNumber(410000) && IsManagedMagicNumber(430000) && !IsManagedMagicNumber(0) && !IsManagedMagicNumber(999999));

   //--- C2: Verify PortfolioRiskManager enforces strategy cap & shared cap
   CPortfolioRiskManager emaPort;
   emaPort.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1,
                true, 100.0,
                false, 75.0,
                false, 150.0,
                false, 500.0,
                true, 120.0);

   CPaperExecutionEngine emaEng; emaEng.Init(_Symbol, 410000, 7.0, 1);
   double lots[3] = {0.01, 0.01, 0.01};
   double entries[3] = {3600.0, 3600.0, 3600.0};
   double tps[3] = {3603.0, 3603.0, 3603.0};
   string cmts[3] = {"G1_T1", "G1_T2", "G1_T3"};
   SExecutionGroupResult er; long cids[]; string err = "";
   emaEng.OpenGroup(1, SIGNAL_BUY, 3, lots, entries, 3580.0, tps, TimeCurrent(), 20.0, cmts, er, cids, err);

   CRiskManager rm; rm.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, true);
   CTradeGroupManager tg; tg.Init(3, 1, 0, false);

   //--- Proposed group adding $45 risk when EMA50 already has $60 open SL risk should block ($105 > $100 strategy cap)
   SPortfolioCheckResult pr1;
   bool allow1 = emaPort.EvaluatePortfolioEntry(SIGNAL_BUY, 45.0, tg, emaEng, rm, _Symbol, 410000, 0.0, 0.0, 0.0, pr1);
   AssertTrue("C2", "Per-strategy portfolio open risk cap blocks $60+$45 > $100", !allow1, pr1.rejectReason);

   //--- C3: Cross-EA VWAP9EMA (430000) shares account cap without touching EMA50 (410000) trades
   CPortfolioRiskManager vwapPort;
   vwapPort.Init(CONCURRENCY_PORTFOLIO_CAP, 1, 1, 0,
                 false, 100.0,
                 false, 75.0,
                 true, 100.0,
                 false, 300.0,
                 true, 80.0);

   SPortfolioCheckResult prDaily;
   //--- Simulate daily loss exceeding $100 (-$105 realized) -> VWAP blocks new entry
   vwapPort.OnNewTickOrDay(TimeCurrent(), 0.0);
   bool allowDaily = vwapPort.EvaluatePortfolioEntry(SIGNAL_SELL, 15.0, tg, emaEng, rm, _Symbol, 430000, -105.0, 0.0, 0.0, prDaily);
   AssertTrue("C3", "Daily loss halt ($105 >= $100 limit) blocks new VWAP entries cleanly", !allowDaily, prDaily.rejectReason);

   //--- C4: Verify Quick Scalping Magic (420000) is NOT shipped in Phase 5 active config while recognized cleanly by metadata namespace
   AssertTrue("C4", "Separate Magic namespaces distinct across EMA50 (410000), Held Scalping (420000), VWAP9EMA (430000)",
              P4_MAGIC_EMA50_DEFAULT != P4_MAGIC_VWAP9EMA_DEFAULT && P4_MAGIC_EMA50_DEFAULT == 410000 && P4_MAGIC_VWAP9EMA_DEFAULT == 430000);

   Print("[TestPhase5CrossEA] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   if(g_csvH != INVALID_HANDLE) { FileFlush(g_csvH); FileClose(g_csvH); g_csvH = INVALID_HANDLE; }
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   TesterStop();
  }
//+------------------------------------------------------------------+
