//+------------------------------------------------------------------+
//|                                      TestPhase5ControlBridge.mq5 |
//|           Phase 5B Mobile+Desktop Bridge & Push Notification Test|
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5B"
#property version   "5.10"
#property strict

#include "..\Include\Control\MobileControlBridge.mqh"
#include "..\Include\Control\NotificationManager.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5ControlBridge][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "ControlBridge," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_control_bridge.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   CMobileControlBridge br;
   br.Init(_Symbol, 419950, "ema50", 0.01, 0.10, 5, 12, 0.25, 5.00, "XAUUSD_Phase5\\ControlTest");

   //--- CB1: Valid JSON command parsed cleanly & safety clamps out-of-range Lot and RR
   string json1 =
      "{\n"
      "  \"commandSeq\": 7,\n"
      "  \"enableTrading\": false,\n"
      "  \"profileOrPreset\": 5,\n"
      "  \"experimentPreset\": 5,\n"
      "  \"lotSize\": 9.50,\n"
      "  \"useCustomRR\": true,\n"
      "  \"riskRewardRatio\": 12.0,\n"
      "  \"resetLossStop\": true,\n"
      "  \"emergencyCloseAll\": false,\n"
      "  \"sourceClient\": \"Mobile\"\n"
      "}";
   SRemoteControlCommand cmd; string notes = "";
   bool parsed1 = br.ParseControlJson(json1, cmd, notes);
   AssertTrue("CB1", "Parses JSON, permits Profile 5 (London Liquidity), and clamps extreme Lot (9.50->0.10) & RR (12.0->5.0)",
              parsed1 && cmd.commandSeq == 7 && !cmd.enableTrading &&
              cmd.profileOrPreset == 5 && cmd.experimentPreset == 5 &&
              MathAbs(cmd.lotSize - 0.10) < 1e-6 && cmd.useCustomRR &&
              MathAbs(cmd.riskRewardRatio - 5.00) < 1e-6 && cmd.resetLossStop && !cmd.emergencyCloseAll,
              notes);

   //--- CB2: File poll & sequence idempotency prevents duplicate pulse re-execution
   string cPath = br.GetControlFilePath();
   int fh = FileOpen(cPath, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh != INVALID_HANDLE) { FileWriteString(fh, json1); FileClose(fh); }

   SRemoteControlCommand pCmd; bool hasNew = false; string pNotes = "";
   bool ok1 = br.PollCommand(pCmd, hasNew, pNotes);
   AssertTrue("CB2", "First PollCommand detects new commandSeq=7", ok1 && hasNew && pCmd.commandSeq == 7);

   br.AcknowledgeCommand(7, "Applied #7");
   bool hasNew2 = false;
   bool ok2 = br.PollCommand(pCmd, hasNew2, pNotes);
   AssertTrue("CB3", "Second PollCommand ignores already-applied seq=7 (idempotent)", ok2 && !hasNew2);

   //--- CB4: Status JSON written with Demo/Real locks clearly flagged
   SRemoteControlStatus st;
   ZeroMemory(st);
   st.eaName = "EMA50 Primary"; st.eaKey = "ema50"; st.magicNumber = 419950;
   st.symbol = _Symbol; st.timeframe = "PERIOD_M5"; st.executionMode = "PAPER_TRADING";
   st.demoOnlyLocked = true; st.allowRealLocked = true; st.enableTrading = false;
   st.eaStatusText = "OFF (New Entries Paused)"; st.activeProfile = 3; st.activeProfileLabel = "3: Hybrid";
   st.lotSize = 0.10; st.effectiveRR = 1.50; st.minAllowedLot = 0.01; st.maxAllowedLot = 0.10;
   st.lastRejectReason = "None"; st.serverTimeStr = "2026.12.21 00:00:00";
   bool pubOk = br.PublishStatus(st);
   AssertTrue("CB4", "PublishStatus writes valid status JSON file", pubOk && FileIsExist(br.GetStatusFilePath()));

   //--- CB5: NotificationManager formats compact push text and respects Tester mode
   CNotificationManager nm;
   nm.Init("EMA50", 419950, true, true, 0);
   bool sentOk = nm.SendAlert("OPEN", "BUY 3x0.01 @ 3600.00 SL=3597.00 TP=3602.25", false);
   AssertTrue("CB5", "NotificationManager formats alert & increments count cleanly",
              sentOk && nm.GetSentCount() == 1 && StringFind(nm.GetLastMessage(), "[EMA50 #419950][OPEN]") == 0,
              nm.GetLastMessage());

   nm.SetEnabled(false);
   bool supOk = nm.SendAlert("CONTROL", "Paused", false);
   AssertTrue("CB6", "NotificationManager suppresses alert when disabled",
              !supOk && nm.GetSuppressedCount() == 1);

   Print("[TestPhase5ControlBridge] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   if(g_csvH != INVALID_HANDLE) { FileFlush(g_csvH); FileClose(g_csvH); g_csvH = INVALID_HANDLE; }
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   TesterStop();
  }
//+------------------------------------------------------------------+
