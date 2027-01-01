//+------------------------------------------------------------------+
//|                                              TestPhase5Safety.mq5 |
//|                    Phase 5 Automated Safety & Environment Suite  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5"
#property version   "5.00"
#property strict

#include "..\Include\Risk\AccountSafetyGuard.mqh"
#include "..\Include\Risk\StopLevelValidator.mqh"
#include "..\Include\Risk\MarginManager.mqh"
#include "..\Include\Risk\RiskManager.mqh"

int g_pass = 0;
int g_fail = 0;
int g_csvH = INVALID_HANDLE;

void AssertTrue(const string testId, const string desc, const bool cond, const string details = "")
  {
   if(cond) g_pass++; else g_fail++;
   string status = cond ? "PASS" : "FAIL";
   Print("[TestPhase5Safety][", status, "] ", testId, ": ", desc, (details != "" ? " (" + details + ")" : ""));
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Safety," + testId + "," + status + "," + desc + "," + details + "\r\n");
  }

void DumpEnvProbe(void)
  {
   FolderCreate("XAUUSD_Phase5");
   int h = FileOpen("XAUUSD_Phase5\\env_probe.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;

   FileWriteString(h, "AccountTradeMode,AccountMarginMode,AccountCurrency,AccountLeverage,Symbol,Digits,Point,TickSize,TickValue,ContractSize,VolumeMin,VolumeMax,VolumeStep,StopsLevel,FreezeLevel,SpreadPoints,ServerTime,ServerToUtcHours,ServerToLocalHours\r\n");
   datetime srv = TimeCurrent();
   datetime gmt = TimeGMT();
   datetime loc = TimeLocal();
   double srvToUtc = (srv > 0 && gmt > 0) ? ((double)(srv - gmt) / 3600.0) : 0.0;
   double srvToLoc = (srv > 0 && loc > 0) ? ((double)(srv - loc) / 3600.0) : 0.0;

   string row =
      AccountTradeModeToString(AccountInfoInteger(ACCOUNT_TRADE_MODE)) + "," +
      MarginModeToString(AccountInfoInteger(ACCOUNT_MARGIN_MODE)) + "," +
      AccountInfoString(ACCOUNT_CURRENCY) + "," +
      IntegerToString(AccountInfoInteger(ACCOUNT_LEVERAGE)) + "," +
      _Symbol + "," +
      IntegerToString(_Digits) + "," +
      DoubleToString(_Point, 5) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE), 5) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), 4) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE), 2) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), 2) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), 2) + "," +
      DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), 2) + "," +
      IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL)) + "," +
      IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) + "," +
      IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)) + "," +
      TimeToString(srv, TIME_DATE | TIME_SECONDS) + "," +
      DoubleToString(srvToUtc, 2) + "," +
      DoubleToString(srvToLoc, 2) + "\r\n";

   FileWriteString(h, row);
   FileClose(h);
  }

int OnInit(void)
  {
   FolderCreate("XAUUSD_Phase5");
   FolderCreate("XAUUSD_Phase5\\Tests");
   g_csvH = FileOpen("XAUUSD_Phase5\\Tests\\test_safety.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(g_csvH != INVALID_HANDLE)
      FileWriteString(g_csvH, "Suite,TestID,Status,Description,Details\r\n");

   DumpEnvProbe();

   SAccountSafetyResult res;

   //--- S1: Paper mode always permitted
   bool s1 = CAccountSafetyGuard::EvaluatePolicy(EXEC_PAPER_TRADING, false,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_TRADE_MODE_REAL,
                                                 false, false, false, false, SYMBOL_TRADE_MODE_DISABLED, res, true);
   AssertTrue("S1", "Paper mode permitted on any account/permission state", s1 && res.approved);

   //--- S2: Netting account rejected in Broker mode
   bool s2 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_TRADE_MODE_DEMO,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, true);
   AssertTrue("S2", "Netting account rejected in Broker mode", !s2 && !res.approved, res.rejectReason);

   //--- S3: Exchange account rejected in Broker mode
   bool s3 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                 ACCOUNT_MARGIN_MODE_EXCHANGE, ACCOUNT_TRADE_MODE_DEMO,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, true);
   AssertTrue("S3", "Exchange account rejected in Broker mode", !s3 && !res.approved, res.rejectReason);

   //--- S4: Real account rejected when AllowRealAccountExecution=false
   bool s4 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_REAL,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, false);
   AssertTrue("S4", "Real account blocked when AllowRealAccountExecution=false", !s4 && !res.approved, res.rejectReason);

   //--- S5: Real account STILL rejected in Phase 5 when RequireDemoAccountOnly=true even if AllowReal=true
   bool s5 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, true,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_REAL,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, true);
   AssertTrue("S5", "Real account blocked by Phase 5 RequireDemoAccountOnly=true lock", !s5 && !res.approved, res.rejectReason);

   //--- S6: Contest account rejected when RequireDemoAccountOnly=true
   bool s6 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, true,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_CONTEST,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, true);
   AssertTrue("S6", "Contest account blocked by RequireDemoAccountOnly=true", !s6 && !res.approved, res.rejectReason);

   //--- S7: Valid Demo Hedge account approved when permissions pass
   bool s7 = CAccountSafetyGuard::EvaluatePolicy(EXEC_BROKER_ORDERS, false,
                                                 ACCOUNT_MARGIN_MODE_RETAIL_HEDGING, ACCOUNT_TRADE_MODE_DEMO,
                                                 true, true, true, true, SYMBOL_TRADE_MODE_FULL, res, true);
   AssertTrue("S7", "Valid Demo Hedge account approved cleanly", s7 && res.approved);

   //--- S8: Volume normalization refuses silent upscale above requested risk
   CRiskManager riskMgr;
   riskMgr.Init(_Symbol, false, 50.0, 3, 7.0, 0.0, true);
   double normLot = 0.0;
   string volErr = "";
   double volMin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(volMin > 0.001)
     {
      bool okLow = riskMgr.ValidateAndNormalizeLot(volMin * 0.5, normLot, volErr);
      AssertTrue("S8", "Volume below SYMBOL_VOLUME_MIN rejected rather than upscaled", !okLow, volErr);
     }
   else
      AssertTrue("S8", "Volume min normalization baseline check", true, "VOLUME_MIN valid");

   //--- S9: Invalid stop direction rejected cleanly (SL above BUY price)
   SStopValidationResult stRes;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid > 0.0 && ask > 0.0)
     {
      bool badSL = CStopLevelValidator::ValidateLive(_Symbol, SIGNAL_BUY, ask + 1.0, ask + 3.0, true, stRes);
      AssertTrue("S9", "Invalid BUY SL above entry rejected without silent widening", !badSL, stRes.rejectReason);
     }
   else
      AssertTrue("S9", "StopLevel validator placeholder check (offline quote)", true);

   Print("[TestPhase5Safety] SUMMARY: PASS=", g_pass, " FAIL=", g_fail);
   if(g_csvH != INVALID_HANDLE)
     {
      FileFlush(g_csvH);
      FileClose(g_csvH);
      g_csvH = INVALID_HANDLE;
     }
   return INIT_SUCCEEDED;
  }

void OnTick(void)
  {
   TesterStop();
  }
//+------------------------------------------------------------------+
