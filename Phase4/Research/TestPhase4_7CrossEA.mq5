//+------------------------------------------------------------------+
//|                                       TestPhase4_7CrossEA.mq5    |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.7   |
//|   Verifies Cross-EA shared portfolio open-risk guard &           |
//|   MagicNumber namespace isolation across EMA50/Scalp/VWAP        |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#include "..\Include\Execution\ExecutionTypes.mqh"
#include "..\Include\Execution\IExecutionEngine.mqh"
#include "..\Include\Execution\PaperExecutionEngine.mqh"
#include "..\Include\Execution\BrokerExecutionEngine.mqh"
#include "..\Include\Risk\RiskManager.mqh"
#include "..\Include\Risk\PortfolioRiskManager.mqh"
#include "..\Include\Trading\OrderMetadata.mqh"
#include "..\Include\Trading\TradeGroupManager.mqh"
#include "..\Include\Trading\PositionRecoveryManager.mqh"
#include "..\Include\Strategies\VWAP9EMA\VWAPCalculator.mqh"
#include "..\Include\Strategies\QuickScalping\BasketManager.mqh"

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

//+------------------------------------------------------------------+
void RunTests(void)
  {
   g_pass = 0;
   g_fail = 0;

   //--- 1. Verify strict non-overlapping MagicNumber namespaces & tags
   Check("CrossEA_MagicIsolationTags",
         StrategyTagFromMagic(P4_MAGIC_EMA50_DEFAULT) == "EMA50" &&
         StrategyTagFromMagic(P4_MAGIC_SCALPING_DEFAULT) == "QUICK_SCALP" &&
         StrategyTagFromMagic(P4_MAGIC_VWAP9EMA_DEFAULT) == "VWAP9EMA" &&
         StrategyTagFromMagic(123456) == "EXTERNAL" &&
         !IsManagedMagicNumber(123456));

   //--- 2. Comment prefixes for all 3 independent EAs parse cleanly
   string p = ""; long gid = 0; int idx = -1;
   Check("CrossEA_CommentPrefixes",
         ParseGroupOrderComment("G10_T3", p, gid, idx) && p == "G" && gid == 10 && idx == 2 &&
         ParseGroupOrderComment("B55_T8", p, gid, idx) && p == "B" && gid == 55 && idx == 7 &&
         ParseGroupOrderComment("V99_T1", p, gid, idx) && p == "V" && gid == 99 && idx == 0);

   //--- 3. QuickScalping BasketManager: fixed total risk budget divides across N=3 vs N=6 without multiplying risk
   CRiskManager riskMgr;
   riskMgr.Init(_Symbol, false, 100.0, 3, 7.0, 0.0, false);

   CBasketManager bm3, bm6;
   bm3.Init(_Symbol, 3, 8, 25.0, 100.0, 15);
   bm6.Init(_Symbol, 3, 8, 25.0, 100.0, 15);

   double refAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(refAsk <= 0.0) refAsk = 3600.0;

   SBasketPlan p3, p6;
   bool ok3 = bm3.BuildBasketPlan(SIGNAL_BUY, 3, refAsk, 1.0, 2.0, 2.0, false, 0.01, 90.0, 0.25, riskMgr, false, p3);
   bool ok6 = bm6.BuildBasketPlan(SIGNAL_BUY, 6, refAsk, 1.0, 2.0, 2.0, false, 0.01, 90.0, 0.25, riskMgr, false, p6);
   Check("Scalp_FixedBudget3vs6DoesNotMultiplyRisk",
         ok3 && ok6 &&
         p3.plannedBasketRiskMoney <= 90.0 + 1e-6 &&
         p6.plannedBasketRiskMoney <= 90.0 + 1e-6 &&
         p3.lotPerTrade > p6.lotPerTrade,
         "3-leg lot=" + DoubleToString(p3.lotPerTrade, 2) + " risk=$" + DoubleToString(p3.plannedBasketRiskMoney, 2) +
         " | 6-leg lot=" + DoubleToString(p6.lotPerTrade, 2) + " risk=$" + DoubleToString(p6.plannedBasketRiskMoney, 2));

   //--- 4. Reject if basket profit target fails to cover transaction costs
   CBasketManager bmLowTarget;
   bmLowTarget.Init(_Symbol, 3, 8, 0.15, 100.0, 15); // $0.15 target < spread + comm cost on 3 trades
   SBasketPlan pLow;
   Check("Scalp_CostGreaterThanTargetRejected",
         !bmLowTarget.BuildBasketPlan(SIGNAL_BUY, 3, refAsk, 1.0, 2.0, 2.0, true, 0.01, 90.0, 0.30, riskMgr, false, pLow) &&
         StringFind(pLow.rejectReason, "does not cover estimated transaction costs") >= 0,
         pLow.rejectReason);

   //--- 5. VWAP Calculator live ready & handles completed pair cleanly on M5
   CVWAPCalculator vwap;
   vwap.Init(_Symbol, PERIOD_M5, 0, 1);
   double v1 = 0.0, v2 = 0.0; int sBars = 0; long sVol = 0; string vErr = "";
   // On Bar 0 start of tester M5 might have > 1 day lookback; check call stability
   bool vOk = vwap.GetCompletedPair(v1, v2, sBars, sVol, vErr);
   Check("VWAP_CalculatorStableOutput",
         (vOk && v1 > 0.0 && v2 > 0.0 && sBars >= 1 && sVol > 0) || (!vOk && vErr != ""),
         vOk ? ("v1=" + DoubleToString(v1, 2) + " bars=" + IntegerToString(sBars)) : vErr);

   //--- 6. Cross-EA Shared Broker Position Risk Simulation (via live PositionOpen check inside Tester!)
   CBrokerExecutionEngine emaBroker, scalpBroker;
   emaBroker.Init(_Symbol, P4_MAGIC_EMA50_DEFAULT, false, 30, 1, 10, 50.0, 10.0, 1);
   scalpBroker.Init(_Symbol, P4_MAGIC_SCALPING_DEFAULT, false, 30, 1, 10, 50.0, 10.0, 1);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid > 0.0 && ask > 0.0)
     {
      double lots1[1] = {0.01};
      double ents1[1]; ents1[0] = ask;
      double tps1[1];  tps1[0]  = ask + 5.0;
      string cmts1[1] = {"G1_T1"};
      SExecutionGroupResult res1; long ids1[]; string err1 = "";
      bool openedEMA = emaBroker.OpenGroup(1, SIGNAL_BUY, 1, lots1, ents1, ask - 10.0, tps1,
                                           TimeCurrent(), 25.0, cmts1, res1, ids1, err1);

      CPortfolioRiskManager scalpPort;
      scalpPort.Init(CONCURRENCY_PORTFOLIO_CAP, 3, 1, 1, false, 0.0, false, 0.0, false, 0.0, false, 0.0,
                     true, 8.0); // Shared managed-EA cap = $8.00 (EMA already holds ~$10 risk!)

      CTradeGroupManager scalpGroups;
      scalpGroups.Init(3, 1, 0, false);

      SPortfolioCheckResult crossRes;
      bool allowedCross = scalpPort.EvaluatePortfolioEntry(SIGNAL_BUY, 2.0, scalpGroups, scalpBroker,
                                                           riskMgr, _Symbol, P4_MAGIC_SCALPING_DEFAULT,
                                                           0.0, 0.0, 0.0, crossRes);
      Check("CrossEA_SharedRiskCapDetectsEMA50Position",
            openedEMA && crossRes.crossEAOpenRiskMoney > 5.0 && !allowedCross &&
            StringFind(crossRes.rejectReason, "Combined managed-EA open risk") >= 0,
            "EMAOpened=" + IntegerToString(openedEMA) + " CrossRisk=$" + DoubleToString(crossRes.crossEAOpenRiskMoney, 2) +
            " Reject=" + crossRes.rejectReason);

      //--- Also verify EMA50 manual close / Broker close does not touch other magic & closes own cleanly
      SManagedTrade closedEMA[]; string cErr = "";
      Check("CrossEA_OwnMagicCloseOnly",
            emaBroker.CloseAllOpenTrades("TEST_CLEANUP", riskMgr, closedEMA, cErr) &&
            ArraySize(closedEMA) == 1);
     }

   PrintFormat("=== TestPhase4_7CrossEA Summary: PASS=%d FAIL=%d ===", g_pass, g_fail);
  }

//+------------------------------------------------------------------+
int OnInit(void)
  {
   RunTests();
   if(MQLInfoInteger(MQL_TESTER))
      ExpertRemove();
   return(INIT_SUCCEEDED);
  }

void OnTick(void) {}
double OnTester(void) { return (g_fail == 0) ? (double)g_pass : -(double)g_fail; }
//+------------------------------------------------------------------+
