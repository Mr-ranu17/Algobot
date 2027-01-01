//+------------------------------------------------------------------+
//|                                                  RiskManager.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Broker specs, SYMBOL_VOLUME_LIMIT, slippage, swap & group risk |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_RISK_MANAGER_MQH__
#define __P4_RISK_MANAGER_MQH__

#include "..\Execution\ExecutionTypes.mqh"
#include "StopLevelValidator.mqh"

//+------------------------------------------------------------------+
struct SGroupRiskCheck
  {
   bool     approved;
   double   normalizedLotPerTrade;
   double   singleTradeRiskMoney;
   double   totalGroupRiskMoney;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
class CRiskManager
  {
private:
   string   m_symbol;
   bool     m_enableMaxGroupRisk;
   double   m_maxGroupRiskMoney;
   int      m_maxConsecutiveLosses;
   double   m_commissionPerLotRoundTrip;
   double   m_slippagePointsPerSide;
   bool     m_simulateSwap;

   double   GetExistingSymbolExposureLots(void) const;

public:
                     CRiskManager(void);

   void              Init(const string symbol,
                          const bool enableMaxGroupRisk,
                          const double maxGroupRiskMoney,
                          const int maxConsecutiveLosses,
                          const double commissionPerLotRoundTrip = 7.0,
                          const double slippagePointsPerSide = 0.0,
                          const bool simulateSwap = true);

   double            GetCommissionPerLotRoundTrip(void) const { return m_commissionPerLotRoundTrip; }
   double            GetSlippagePrice(void) const;
   double            ApplyEntrySlippage(const ENUM_SIGNAL_DIRECTION direction, const double quotePrice) const;
   double            ApplyExitSlippage(const ENUM_SIGNAL_DIRECTION direction, const double exitPrice) const;

   //--- Pure volume spec validator (for deterministic tests + live checks)
   static bool       ValidateVolumeSpec(const double requestedLot,
                                        const double volMin,
                                        const double volMax,
                                        const double volStep,
                                        const double volLimit,
                                        const double existingSymbolVolume,
                                        const int proposedTradeCount,
                                        double &outNormalizedLot,
                                        string &outReason);

   bool              ValidateAndNormalizeLot(const double requestedLot,
                                             const int proposedTradeCount,
                                             const bool checkVolumeLimit,
                                             double &outNormalizedLot,
                                             string &outReason) const;

   bool              ValidateAndNormalizeLot(const double requestedLot,
                                             double &outNormalizedLot,
                                             string &outReason) const
     {
      return ValidateAndNormalizeLot(requestedLot, 1, false, outNormalizedLot, outReason);
     }

   bool              CalculateMonetaryPL(const ENUM_SIGNAL_DIRECTION direction,
                                         const double lotSize,
                                         const double openPrice,
                                         const double closePrice,
                                         double &outMoneyPL) const;

   double            CalculateDailyRolloverSwap(const ENUM_SIGNAL_DIRECTION direction,
                                                const double lotSize,
                                                const datetime rolloverDate) const;

   bool              CalculatePlannedTradeRisk(const ENUM_SIGNAL_DIRECTION direction,
                                               const double lotSize,
                                               const double entryPrice,
                                               const double stopLoss,
                                               double &outRiskMoney) const;

   bool              EvaluateOpportunityRisk(const ENUM_SIGNAL_DIRECTION direction,
                                             const double requestedLotPerTrade,
                                             const int tradesPerOpportunity,
                                             const double &entryPrices[],
                                             const double stopLoss,
                                             const int currentConsecutiveLosses,
                                             const bool isStoppedByLossLimit,
                                             const bool enforceVolumeLimit,
                                             SGroupRiskCheck &outResult) const;

   bool              EvaluateOpportunityRisk(const ENUM_SIGNAL_DIRECTION direction,
                                             const double requestedLotPerTrade,
                                             const int tradesPerOpportunity,
                                             const double &entryPrices[],
                                             const double stopLoss,
                                             const int currentConsecutiveLosses,
                                             const bool isStoppedByLossLimit,
                                             SGroupRiskCheck &outResult) const
     {
      return EvaluateOpportunityRisk(direction,
                                     requestedLotPerTrade,
                                     tradesPerOpportunity,
                                     entryPrices,
                                     stopLoss,
                                     currentConsecutiveLosses,
                                     isStoppedByLossLimit,
                                     true,
                                     outResult);
     }
  };

//+------------------------------------------------------------------+
CRiskManager::CRiskManager(void)
   : m_symbol(""),
     m_enableMaxGroupRisk(false),
     m_maxGroupRiskMoney(0.0),
     m_maxConsecutiveLosses(3),
     m_commissionPerLotRoundTrip(7.0),
     m_slippagePointsPerSide(0.0),
     m_simulateSwap(true)
  {
  }

//+------------------------------------------------------------------+
void CRiskManager::Init(const string symbol,
                        const bool enableMaxGroupRisk,
                        const double maxGroupRiskMoney,
                        const int maxConsecutiveLosses,
                        const double commissionPerLotRoundTrip,
                        const double slippagePointsPerSide,
                        const bool simulateSwap)
  {
   m_symbol                    = symbol;
   m_enableMaxGroupRisk        = enableMaxGroupRisk;
   m_maxGroupRiskMoney         = maxGroupRiskMoney;
   m_maxConsecutiveLosses      = maxConsecutiveLosses;
   m_commissionPerLotRoundTrip = MathMax(0.0, commissionPerLotRoundTrip);
   m_slippagePointsPerSide     = MathMax(0.0, slippagePointsPerSide);
   m_simulateSwap              = simulateSwap;
  }

//+------------------------------------------------------------------+
double CRiskManager::GetExistingSymbolExposureLots(void) const
  {
   double total = 0.0;
   int posTotal = PositionsTotal();
   for(int i = 0; i < posTotal; i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == m_symbol)
         total += PositionGetDouble(POSITION_VOLUME);
     }

   int ordTotal = OrdersTotal();
   for(int i = 0; i < ordTotal; i++)
     {
      ulong ordTicket = OrderGetTicket(i);
      if(ordTicket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == m_symbol)
         total += OrderGetDouble(ORDER_VOLUME_CURRENT);
     }

   return total;
  }

//+------------------------------------------------------------------+
double CRiskManager::GetSlippagePrice(void) const
  {
   if(m_slippagePointsPerSide <= 0.0)
      return 0.0;
   double pt = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   if(pt <= 0.0) pt = _Point;
   return P4NormalizePriceToTick(m_symbol, m_slippagePointsPerSide * pt);
  }

//+------------------------------------------------------------------+
double CRiskManager::ApplyEntrySlippage(const ENUM_SIGNAL_DIRECTION direction, const double quotePrice) const
  {
   double slip = GetSlippagePrice();
   if(slip <= 0.0) return quotePrice;
   return (direction == SIGNAL_BUY)
          ? P4NormalizePriceToTick(m_symbol, quotePrice + slip)
          : P4NormalizePriceToTick(m_symbol, quotePrice - slip);
  }

//+------------------------------------------------------------------+
double CRiskManager::ApplyExitSlippage(const ENUM_SIGNAL_DIRECTION direction, const double exitPrice) const
  {
   double slip = GetSlippagePrice();
   if(slip <= 0.0) return exitPrice;
   return (direction == SIGNAL_BUY)
          ? P4NormalizePriceToTick(m_symbol, exitPrice - slip)
          : P4NormalizePriceToTick(m_symbol, exitPrice + slip);
  }

//+------------------------------------------------------------------+
bool CRiskManager::ValidateVolumeSpec(const double requestedLot,
                                      const double volMin,
                                      const double volMax,
                                      const double volStep,
                                      const double volLimit,
                                      const double existingSymbolVolume,
                                      const int proposedTradeCount,
                                      double &outNormalizedLot,
                                      string &outReason)
  {
   outNormalizedLot = 0.0;
   outReason        = "";

   if(!MathIsValidNumber(requestedLot) || requestedLot <= 0.0)
     {
      outReason = "Requested lot size must be positive";
      return false;
     }

   if(proposedTradeCount <= 0)
     {
      outReason = "Proposed trade count must be positive";
      return false;
     }

   if(volMin <= 0.0 || volMax <= 0.0 || volStep <= 0.0)
     {
      outReason = "Broker symbol volume specs unavailable";
      return false;
     }

   //--- Never silently bump volume up to meet SYMBOL_VOLUME_MIN
   if(requestedLot < volMin - 1e-12 || requestedLot > volMax + 1e-12)
     {
      outReason = "Lot size outside symbol volume bounds [" + DoubleToString(volMin, 4) +
                  ", " + DoubleToString(volMax, 4) + "]";
      return false;
     }

   double steps = MathRound((requestedLot - volMin) / volStep);
   double norm  = NormalizeDouble(volMin + steps * volStep, 8);
   if(MathAbs(norm - requestedLot) > (volStep * 0.01))
     {
      outReason = "Lot size does not align with symbol volume step (" + DoubleToString(volStep, 4) + ")";
      return false;
     }

   if(volLimit > 0.0)
     {
      double projected = existingSymbolVolume + (norm * (double)proposedTradeCount);
      if(projected > volLimit + 1e-12)
        {
         outReason = "Projected symbol volume (" + DoubleToString(projected, 2) +
                     ") exceeds SYMBOL_VOLUME_LIMIT (" + DoubleToString(volLimit, 2) + ")";
         return false;
        }
     }

   outNormalizedLot = norm;
   return true;
  }

//+------------------------------------------------------------------+
bool CRiskManager::ValidateAndNormalizeLot(const double requestedLot,
                                           const int proposedTradeCount,
                                           const bool checkVolumeLimit,
                                           double &outNormalizedLot,
                                           string &outReason) const
  {
   double volMin   = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
   double volMax   = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
   double volStep  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
   double volLimit = checkVolumeLimit ? SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_LIMIT) : 0.0;
   double existing = (checkVolumeLimit && volLimit > 0.0) ? GetExistingSymbolExposureLots() : 0.0;

   return ValidateVolumeSpec(requestedLot,
                             volMin,
                             volMax,
                             volStep,
                             volLimit,
                             existing,
                             proposedTradeCount,
                             outNormalizedLot,
                             outReason);
  }

//+------------------------------------------------------------------+
bool CRiskManager::CalculateMonetaryPL(const ENUM_SIGNAL_DIRECTION direction,
                                       const double lotSize,
                                       const double openPrice,
                                       const double closePrice,
                                       double &outMoneyPL) const
  {
   outMoneyPL = 0.0;
   if((direction != SIGNAL_BUY && direction != SIGNAL_SELL) ||
      lotSize <= 0.0 || openPrice <= 0.0 || closePrice <= 0.0)
      return false;

   ENUM_ORDER_TYPE orderType = (direction == SIGNAL_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double profit = 0.0;
   if(OrderCalcProfit(orderType, m_symbol, lotSize, openPrice, closePrice, profit) &&
      MathIsValidNumber(profit))
     {
      outMoneyPL = profit;
      return true;
     }

   double tickSize  = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
   double priceDiff = (direction == SIGNAL_BUY) ? (closePrice - openPrice) : (openPrice - closePrice);
   double tickValue = (priceDiff < 0.0)
                      ? SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_LOSS)
                      : SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   if(tickValue <= 0.0)
      tickValue = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE);

   if(tickSize > 0.0 && tickValue > 0.0)
     {
      outMoneyPL = (priceDiff / tickSize) * tickValue * lotSize;
      return MathIsValidNumber(outMoneyPL);
     }
   return false;
  }

//+------------------------------------------------------------------+
double CRiskManager::CalculateDailyRolloverSwap(const ENUM_SIGNAL_DIRECTION direction,
                                                const double lotSize,
                                                const datetime rolloverDate) const
  {
   if(!m_simulateSwap || lotSize <= 0.0)
      return 0.0;

   long swapMode = SymbolInfoInteger(m_symbol, SYMBOL_SWAP_MODE);
   if(swapMode == SYMBOL_SWAP_MODE_DISABLED)
      return 0.0;

   double swapRate = (direction == SIGNAL_BUY)
                     ? SymbolInfoDouble(m_symbol, SYMBOL_SWAP_LONG)
                     : SymbolInfoDouble(m_symbol, SYMBOL_SWAP_SHORT);
   if(!MathIsValidNumber(swapRate) || MathAbs(swapRate) < 1e-12)
      return 0.0;

   MqlDateTime dt;
   TimeToStruct(rolloverDate, dt);
   long tripleDay = SymbolInfoInteger(m_symbol, SYMBOL_SWAP_ROLLOVER3DAYS);
   int  daysMult  = (dt.day_of_week == (int)tripleDay) ? 3 : 1;

   double tickSize  = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
   double point     = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   double tickValue = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE);

   if(swapMode == SYMBOL_SWAP_MODE_POINTS && tickSize > 0.0 && tickValue > 0.0)
     {
      double perPointValue = tickValue * (point / tickSize);
      return swapRate * perPointValue * lotSize * daysMult;
     }

   if(swapMode == SYMBOL_SWAP_MODE_CURRENCY_SYMBOL || swapMode == SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT)
      return swapRate * lotSize * daysMult;

   if(swapMode == SYMBOL_SWAP_MODE_INTEREST_OPEN || swapMode == SYMBOL_SWAP_MODE_INTEREST_CURRENT)
     {
      double contract = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_CONTRACT_SIZE);
      double refPrice = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      if(contract > 0.0 && refPrice > 0.0)
         return (contract * lotSize * refPrice * (swapRate / 100.0) / 360.0) * daysMult;
     }

   return 0.0;
  }

//+------------------------------------------------------------------+
bool CRiskManager::CalculatePlannedTradeRisk(const ENUM_SIGNAL_DIRECTION direction,
                                             const double lotSize,
                                             const double entryPrice,
                                             const double stopLoss,
                                             double &outRiskMoney) const
  {
   outRiskMoney = 0.0;
   double effectiveSL = ApplyExitSlippage(direction, stopLoss);
   double plAtSL = 0.0;
   if(!CalculateMonetaryPL(direction, lotSize, entryPrice, effectiveSL, plAtSL))
      return false;
   if(plAtSL >= 0.0)
      return false;

   double commission = m_commissionPerLotRoundTrip * lotSize;
   outRiskMoney      = MathAbs(plAtSL) + commission;
   return (outRiskMoney > 0.0 && MathIsValidNumber(outRiskMoney));
  }

//+------------------------------------------------------------------+
bool CRiskManager::EvaluateOpportunityRisk(const ENUM_SIGNAL_DIRECTION direction,
                                           const double requestedLotPerTrade,
                                           const int tradesPerOpportunity,
                                           const double &entryPrices[],
                                           const double stopLoss,
                                           const int currentConsecutiveLosses,
                                           const bool isStoppedByLossLimit,
                                           const bool enforceVolumeLimit,
                                           SGroupRiskCheck &outResult) const
  {
   outResult.approved              = false;
   outResult.normalizedLotPerTrade = 0.0;
   outResult.singleTradeRiskMoney  = 0.0;
   outResult.totalGroupRiskMoney   = 0.0;
   outResult.rejectReason          = "";

   if(isStoppedByLossLimit || currentConsecutiveLosses >= m_maxConsecutiveLosses)
     {
      outResult.rejectReason = "Stopped after " + IntegerToString(currentConsecutiveLosses) +
                               " consecutive losing groups";
      return false;
     }

   if(tradesPerOpportunity <= 0 || ArraySize(entryPrices) != tradesPerOpportunity)
     {
      outResult.rejectReason = "Invalid trade count or entry prices";
      return false;
     }

   double normLot = 0.0;
   string lotReason = "";
   if(!ValidateAndNormalizeLot(requestedLotPerTrade, tradesPerOpportunity, enforceVolumeLimit, normLot, lotReason))
     {
      outResult.rejectReason = lotReason;
      return false;
     }

   double totalRisk = 0.0;
   double firstRisk = 0.0;
   for(int i = 0; i < tradesPerOpportunity; i++)
     {
      double tradeRisk = 0.0;
      if(!CalculatePlannedTradeRisk(direction, normLot, entryPrices[i], stopLoss, tradeRisk))
        {
         outResult.rejectReason = "Failed to calculate monetary risk for trade #" + IntegerToString(i + 1);
         return false;
        }
      if(i == 0) firstRisk = tradeRisk;
      totalRisk += tradeRisk;
     }

   outResult.normalizedLotPerTrade = normLot;
   outResult.singleTradeRiskMoney  = firstRisk;
   outResult.totalGroupRiskMoney   = totalRisk;

   if(m_enableMaxGroupRisk)
     {
      if(!MathIsValidNumber(m_maxGroupRiskMoney) || m_maxGroupRiskMoney <= 0.0)
        {
         outResult.rejectReason = "MaximumGroupRiskMoney <= 0 while enabled";
         return false;
        }
      if(totalRisk > m_maxGroupRiskMoney + 1e-8)
        {
         outResult.rejectReason = "Planned group risk ($" + DoubleToString(totalRisk, 2) +
                                  ") exceeds group cap ($" + DoubleToString(m_maxGroupRiskMoney, 2) + ")";
         return false;
        }
     }

   outResult.approved = true;
   return true;
  }

#endif // __P4_RISK_MANAGER_MQH__
//+------------------------------------------------------------------+
