//+------------------------------------------------------------------+
//|                                                BasketManager.mqh |
//|                     XAUUSD Quick Scalping EA - Phase 4.5         |
//|   Batch sizing (fixed basket risk budget across 3-8 trades),     |
//|   cost-to-target check, net basket TP/SL/timeout monitoring      |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_QUICK_SCALP_BASKET_MANAGER_MQH__
#define __P4_QUICK_SCALP_BASKET_MANAGER_MQH__

#include "..\..\Execution\IExecutionEngine.mqh"
#include "..\..\Risk\RiskManager.mqh"
#include "..\..\Risk\StopLevelValidator.mqh"

//+------------------------------------------------------------------+
struct SBasketPlan
  {
   bool     approved;
   int      tradeCount;
   double   lotPerTrade;
   double   totalBatchLots;
   double   protectiveSL;
   double   protectiveTP;
   double   plannedBasketRiskMoney;
   double   estimatedCostMoney;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
struct SBasketMonitorAction
  {
   bool     shouldClose;
   long     groupId;
   string   closeReason;
   double   floatingNetPL;
   int      elapsedSeconds;
  };

//+------------------------------------------------------------------+
class CBasketManager
  {
private:
   string   m_symbol;
   int      m_minTrades;
   int      m_maxTrades;
   double   m_basketProfitTargetMoney;
   double   m_maxBasketLossMoney;
   int      m_maxHoldSeconds;

public:
            CBasketManager(void);

   void     Init(const string symbol,
                 const int minTrades,
                 const int maxTrades,
                 const double basketProfitTargetMoney,
                 const double maxBasketLossMoney,
                 const int maxHoldMinutes,
                 const bool allowSingleTrade = false);

   //--- Compute fixed basket risk budget allocation WITHOUT multiplying risk by tradeCount
   bool     BuildBasketPlan(const ENUM_SIGNAL_DIRECTION direction,
                            const int requestedTradeCount,
                            const double entryPrice,
                            const double atr1M,
                            const double slATRMult,
                            const double minProtectiveSLPrice,
                            const bool useFixedLotPerTrade,
                            const double fixedLotPerTrade,
                            const double totalBasketRiskBudgetMoney,
                            const double spreadPrice,
                            const CRiskManager &riskMgr,
                            const bool enforceVolumeLimit,
                            SBasketPlan &outPlan) const;

   //--- Check open basket against Net Profit Target, Max Loss, and Max Hold Time
   bool     EvaluateOpenBasket(const long groupId,
                               const datetime openTime,
                               const datetime nowTime,
                               const IExecutionEngine &engine,
                               SBasketMonitorAction &outAction) const;

   //--- Collect newest-to-oldest (LIFO: N -> N-1 -> ... -> 1) engine indices when last leg reaches profit
   int      CollectLIFOCloseIndices(const long groupId,
                                    const MqlTick &tick,
                                    const double point,
                                    const double lifoTriggerPoints,
                                    const double minTriggerNetMoney,
                                    const double minUnwindLegNetMoney,
                                    const bool strictContiguousLIFO,
                                    const IExecutionEngine &engine,
                                    int &outEngineIndicesLIFO[]) const;
  };

//+------------------------------------------------------------------+
CBasketManager::CBasketManager(void)
   : m_symbol(""),
     m_minTrades(3),
     m_maxTrades(8),
     m_basketProfitTargetMoney(5.0),
     m_maxBasketLossMoney(30.0),
     m_maxHoldSeconds(900)
  {
  }

//+------------------------------------------------------------------+
void CBasketManager::Init(const string symbol,
                          const int minTrades,
                          const int maxTrades,
                          const double basketProfitTargetMoney,
                          const double maxBasketLossMoney,
                          const int maxHoldMinutes,
                          const bool allowSingleTrade)
  {
   m_symbol                  = symbol;
   int minFloor              = allowSingleTrade ? 1 : 3;
   m_minTrades               = MathMax(minFloor, MathMin(8, minTrades));
   m_maxTrades               = MathMax(m_minTrades, MathMin(8, maxTrades));
   m_basketProfitTargetMoney = MathMax(0.10, basketProfitTargetMoney);
   m_maxBasketLossMoney      = MathMax(0.50, maxBasketLossMoney);
   m_maxHoldSeconds          = MathMax(30, maxHoldMinutes * 60);
  }

//+------------------------------------------------------------------+
bool CBasketManager::BuildBasketPlan(const ENUM_SIGNAL_DIRECTION direction,
                                     const int requestedTradeCount,
                                     const double entryPrice,
                                     const double atr1M,
                                     const double slATRMult,
                                     const double minProtectiveSLPrice,
                                     const bool useFixedLotPerTrade,
                                     const double fixedLotPerTrade,
                                     const double totalBasketRiskBudgetMoney,
                                     const double spreadPrice,
                                     const CRiskManager &riskMgr,
                                     const bool enforceVolumeLimit,
                                     SBasketPlan &outPlan) const
  {
   outPlan.approved               = false;
   outPlan.tradeCount             = requestedTradeCount;
   outPlan.lotPerTrade            = 0.0;
   outPlan.totalBatchLots         = 0.0;
   outPlan.protectiveSL           = 0.0;
   outPlan.protectiveTP           = 0.0;
   outPlan.plannedBasketRiskMoney = 0.0;
   outPlan.estimatedCostMoney     = 0.0;
   outPlan.rejectReason           = "";

   if(requestedTradeCount < m_minTrades || requestedTradeCount > m_maxTrades || requestedTradeCount > P4_MAX_GROUP_TRADES)
     {
      outPlan.rejectReason = "TradesPerBatch (" + IntegerToString(requestedTradeCount) +
                             ") outside [" + IntegerToString(m_minTrades) + ".." + IntegerToString(m_maxTrades) + "]";
      return false;
     }

   if(entryPrice <= 0.0 || atr1M <= 0.0)
     {
      outPlan.rejectReason = "Invalid entry price or M1 ATR";
      return false;
     }

   double slDist = MathMax(minProtectiveSLPrice, atr1M * slATRMult);
   slDist = P4NormalizePriceToTick(m_symbol, slDist);
   if(slDist <= 0.0)
     {
      outPlan.rejectReason = "Computed protective SL distance <= 0";
      return false;
     }

   double sl = (direction == SIGNAL_BUY)
               ? P4NormalizePriceToTick(m_symbol, entryPrice - slDist)
               : P4NormalizePriceToTick(m_symbol, entryPrice + slDist);

   if(sl <= 0.0)
     {
      outPlan.rejectReason = "Calculated protective SL <= 0";
      return false;
     }

   //--- Measure monetary SL risk of 1.00 lot at actual protective SL so budget divides cleanly across N positions
   double oneLotSLRisk = 0.0;
   if(!riskMgr.CalculatePlannedTradeRisk(direction, 1.0, entryPrice, sl, oneLotSLRisk) || oneLotSLRisk <= 0.0)
     {
      outPlan.rejectReason = "Unable to compute 1.00 lot planned SL risk";
      return false;
     }

   double chosenLot = 0.0;
   if(useFixedLotPerTrade)
     {
      string lotErr = "";
      if(!riskMgr.ValidateAndNormalizeLot(fixedLotPerTrade, requestedTradeCount, enforceVolumeLimit, chosenLot, lotErr))
        {
         outPlan.rejectReason = lotErr;
         return false;
        }
     }
   else
     {
      double volMin  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double volMax  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
      double volStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      if(volMin <= 0.0 || volStep <= 0.0)
        {
         outPlan.rejectReason = "Symbol volume specifications unavailable";
         return false;
        }

      double totalRawLots   = totalBasketRiskBudgetMoney / oneLotSLRisk;
      double perTradeRawLot = totalRawLots / (double)requestedTradeCount;
      double flooredLot     = volMin + MathFloor((perTradeRawLot - volMin + 1e-12) / volStep) * volStep;
      flooredLot            = NormalizeDouble(flooredLot, 8);

      //--- Never bump lot up past risk budget!
      if(perTradeRawLot + 1e-12 < volMin || flooredLot < volMin - 1e-12)
        {
         outPlan.rejectReason = "Basket risk budget ($" + DoubleToString(totalBasketRiskBudgetMoney, 2) +
                                ") too small to divide across " + IntegerToString(requestedTradeCount) +
                                " trades at min lot " + DoubleToString(volMin, 2);
         return false;
        }

      if(flooredLot > volMax)
         flooredLot = volMax;

      string lotErr = "";
      if(!riskMgr.ValidateAndNormalizeLot(flooredLot, requestedTradeCount, enforceVolumeLimit, chosenLot, lotErr))
        {
         outPlan.rejectReason = lotErr;
         return false;
        }
     }

   double singleTradeRisk = 0.0;
   if(!riskMgr.CalculatePlannedTradeRisk(direction, chosenLot, entryPrice, sl, singleTradeRisk))
     {
      outPlan.rejectReason = "Failed to verify single-trade planned risk";
      return false;
     }

   double totalRisk = singleTradeRisk * (double)requestedTradeCount;
   if(totalRisk > m_maxBasketLossMoney + 1e-8)
     {
      outPlan.rejectReason = "Total planned basket risk ($" + DoubleToString(totalRisk, 2) +
                             ") exceeds MaxBasketLossMoney ($" + DoubleToString(m_maxBasketLossMoney, 2) + ")";
      return false;
     }

   //--- Verify BasketNetProfitTargetMoney > estimated total transaction costs (spread + commission)
   double totalLots = chosenLot * (double)requestedTradeCount;
   double spreadCostMoney = 0.0;
   if(spreadPrice > 0.0)
     {
      double exitRef = (direction == SIGNAL_BUY) ? (entryPrice - spreadPrice) : (entryPrice + spreadPrice);
      double tmpPL = 0.0;
      if(riskMgr.CalculateMonetaryPL(direction, totalLots, entryPrice, exitRef, tmpPL))
         spreadCostMoney = MathAbs(tmpPL);
     }
   double commCostMoney = riskMgr.GetCommissionPerLotRoundTrip() * totalLots;
   double estCost       = spreadCostMoney + commCostMoney;

   if(m_basketProfitTargetMoney <= estCost + 1e-6)
     {
      outPlan.rejectReason = "BasketProfitTarget ($" + DoubleToString(m_basketProfitTargetMoney, 2) +
                             ") does not cover estimated transaction costs ($" + DoubleToString(estCost, 2) + ")";
      return false;
     }

   outPlan.approved               = true;
   outPlan.tradeCount             = requestedTradeCount;
   outPlan.lotPerTrade            = chosenLot;
   outPlan.totalBatchLots         = totalLots;
   outPlan.protectiveSL           = sl;
   outPlan.protectiveTP           = 0.0; // Managed dynamically at net basket target (optional safety TP set by EA)
   outPlan.plannedBasketRiskMoney = totalRisk;
   outPlan.estimatedCostMoney     = estCost;
   return true;
  }

//+------------------------------------------------------------------+
bool CBasketManager::EvaluateOpenBasket(const long groupId,
                                        const datetime openTime,
                                        const datetime nowTime,
                                        const IExecutionEngine &engine,
                                        SBasketMonitorAction &outAction) const
  {
   outAction.shouldClose    = false;
   outAction.groupId        = groupId;
   outAction.closeReason    = "";
   outAction.floatingNetPL  = 0.0;
   outAction.elapsedSeconds = (openTime > 0 && nowTime > openTime) ? (int)(nowTime - openTime) : 0;

   double sumFloatNet = 0.0;
   int    openLegs    = 0;
   int    total       = engine.GetOpenTradeCount();

   for(int i = 0; i < total; i++)
     {
      SManagedTrade tr;
      if(!engine.GetOpenTrade(i, tr)) continue;
      if(tr.groupId != groupId || !tr.isOpen) continue;
      sumFloatNet += tr.floatingPL;
      openLegs++;
     }

   if(openLegs == 0)
      return false;

   outAction.floatingNetPL = sumFloatNet;

   if(sumFloatNet >= m_basketProfitTargetMoney)
     {
      outAction.shouldClose = true;
      outAction.closeReason = "BASKET_TP";
      return true;
     }

   if(sumFloatNet <= -m_maxBasketLossMoney)
     {
      outAction.shouldClose = true;
      outAction.closeReason = "BASKET_SL";
      return true;
     }

   if(outAction.elapsedSeconds >= m_maxHoldSeconds)
     {
      outAction.shouldClose = true;
      outAction.closeReason = "TIMEOUT";
      return true;
     }

   return false;
  }

//+------------------------------------------------------------------+
//| Reverse-order (LIFO: N -> N-1 -> ... -> 1) profit exit check     |
//| Triggers when newest open leg reaches target points & net profit.|
//+------------------------------------------------------------------+
int CBasketManager::CollectLIFOCloseIndices(const long groupId,
                                           const MqlTick &tick,
                                           const double point,
                                           const double lifoTriggerPoints,
                                           const double minTriggerNetMoney,
                                           const double minUnwindLegNetMoney,
                                           const bool strictContiguousLIFO,
                                           const IExecutionEngine &engine,
                                           int &outEngineIndicesLIFO[]) const
  {
   ArrayResize(outEngineIndicesLIFO, 0);
   if(point <= 0.0 || tick.bid <= 0.0 || tick.ask <= 0.0)
      return 0;

   int engIdx[];
   ArrayResize(engIdx, 0);
   int total = engine.GetOpenTradeCount();
   for(int i = 0; i < total; i++)
     {
      SManagedTrade tr;
      if(!engine.GetOpenTrade(i, tr)) continue;
      if(tr.groupId != groupId || !tr.isOpen) continue;
      int n = ArraySize(engIdx);
      ArrayResize(engIdx, n + 1);
      engIdx[n] = i;
     }

   int k = ArraySize(engIdx);
   if(k == 0)
      return 0;

   //--- Inspect the newest/last open trade (#k)
   SManagedTrade lastTr;
   if(!engine.GetOpenTrade(engIdx[k - 1], lastTr))
      return 0;

   double lastPts = (lastTr.direction == SIGNAL_BUY)
                    ? ((tick.bid - lastTr.entryPrice) / point)
                    : ((lastTr.entryPrice - tick.ask) / point);

   if(lastPts + 1e-6 < lifoTriggerPoints || lastTr.floatingPL + 1e-8 < minTriggerNetMoney)
      return 0;

   //--- Walk strictly backwards: k-1 (newest) down to 0 (oldest) => 5, 4, 3, 2, 1
   for(int j = k - 1; j >= 0; j--)
     {
      SManagedTrade leg;
      if(!engine.GetOpenTrade(engIdx[j], leg))
         break;

      if(leg.floatingPL + 1e-8 >= minUnwindLegNetMoney)
        {
         int m = ArraySize(outEngineIndicesLIFO);
         ArrayResize(outEngineIndicesLIFO, m + 1);
         outEngineIndicesLIFO[m] = engIdx[j];
        }
      else if(strictContiguousLIFO)
        {
         break;
        }
     }

   return ArraySize(outEngineIndicesLIFO);
  }

#endif // __P4_QUICK_SCALP_BASKET_MANAGER_MQH__
//+------------------------------------------------------------------+
