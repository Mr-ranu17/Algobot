//+------------------------------------------------------------------+
//|                                                  RiskManager.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|   Broker-aware lot validation, monetary risk & cap enforcement   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property strict

#ifndef __RISK_MANAGER_MQH__
#define __RISK_MANAGER_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
//| Group risk evaluation result                                     |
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
//| Class CRiskManager                                               |
//| Computes broker-accurate monetary risk and enforces limits.      |
//+------------------------------------------------------------------+
class CRiskManager
  {
private:
   string   m_symbol;
   bool     m_enableMaxGroupRisk;
   double   m_maxGroupRiskMoney;
   int      m_maxConsecutiveLosses;
   double   m_commissionPerLotRoundTrip;

public:
                     CRiskManager(void);

   void              Init(const string symbol,
                          const bool enableMaxGroupRisk,
                          const double maxGroupRiskMoney,
                          const int maxConsecutiveLosses,
                          const double commissionPerLotRoundTrip = 0.0);

   //--- Symbol volume validation
   bool              ValidateAndNormalizeLot(const double requestedLot,
                                             double &outNormalizedLot,
                                             string &outReason) const;

   //--- Broker-accurate P/L and risk computation in account currency
   bool              CalculateMonetaryPL(const ENUM_SIGNAL_DIRECTION direction,
                                         const double lotSize,
                                         const double openPrice,
                                         const double closePrice,
                                         double &outMoneyPL) const;

   bool              CalculatePlannedTradeRisk(const ENUM_SIGNAL_DIRECTION direction,
                                               const double lotSize,
                                               const double entryPrice,
                                               const double stopLoss,
                                               double &outRiskMoney) const;

   //--- Full opportunity risk validation (all N trades atomically)
   bool              EvaluateOpportunityRisk(const ENUM_SIGNAL_DIRECTION direction,
                                             const double requestedLotPerTrade,
                                             const int tradesPerOpportunity,
                                             const double &entryPrices[],
                                             const double stopLoss,
                                             const int currentConsecutiveLosses,
                                             const bool isStoppedByLossLimit,
                                             SGroupRiskCheck &outResult) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CRiskManager::CRiskManager(void)
   : m_symbol(""),
     m_enableMaxGroupRisk(false),
     m_maxGroupRiskMoney(0.0),
     m_maxConsecutiveLosses(3),
     m_commissionPerLotRoundTrip(0.0)
  {
  }

//+------------------------------------------------------------------+
//| Initialize risk manager parameters                               |
//+------------------------------------------------------------------+
void CRiskManager::Init(const string symbol,
                        const bool enableMaxGroupRisk,
                        const double maxGroupRiskMoney,
                        const int maxConsecutiveLosses,
                        const double commissionPerLotRoundTrip)
  {
   m_symbol                    = symbol;
   m_enableMaxGroupRisk        = enableMaxGroupRisk;
   m_maxGroupRiskMoney         = maxGroupRiskMoney;
   m_maxConsecutiveLosses      = maxConsecutiveLosses;
   m_commissionPerLotRoundTrip = MathMax(0.0, commissionPerLotRoundTrip);
  }

//+------------------------------------------------------------------+
//| Validate lot size against broker min/max/step specifications     |
//+------------------------------------------------------------------+
bool CRiskManager::ValidateAndNormalizeLot(const double requestedLot,
                                           double &outNormalizedLot,
                                           string &outReason) const
  {
   outNormalizedLot = 0.0;
   outReason        = "";

   if(!MathIsValidNumber(requestedLot) || requestedLot <= 0.0)
     {
      outReason = "Requested lot size must be positive";
      return false;
     }

   double volMin  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
   double volMax  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
   double volStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);

   if(volMin <= 0.0 || volMax <= 0.0 || volStep <= 0.0)
     {
      outReason = "Broker symbol volume specifications unavailable";
      return false;
     }

   if(requestedLot < volMin - 1e-12)
     {
      outReason = "Lot size " + DoubleToString(requestedLot, 4) +
                  " below symbol minimum " + DoubleToString(volMin, 4);
      return false;
     }

   if(requestedLot > volMax + 1e-12)
     {
      outReason = "Lot size " + DoubleToString(requestedLot, 4) +
                  " exceeds symbol maximum " + DoubleToString(volMax, 4);
      return false;
     }

   double steps = MathRound((requestedLot - volMin) / volStep);
   double norm  = NormalizeDouble(volMin + steps * volStep, 8);
   if(MathAbs(norm - requestedLot) > (volStep * 0.01))
     {
      outReason = "Lot size " + DoubleToString(requestedLot, 4) +
                  " does not align with volume step " + DoubleToString(volStep, 4);
      return false;
     }

   outNormalizedLot = norm;
   return true;
  }

//+------------------------------------------------------------------+
//| Calculate exact monetary P/L using OrderCalcProfit + fallback    |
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

   //--- Fallback using broker tick size and tick value (loss/profit)
   double tickSize = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
   double priceDiff = (direction == SIGNAL_BUY) ? (closePrice - openPrice) : (openPrice - closePrice);
   double tickValue = (priceDiff < 0.0)
                      ? SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_LOSS)
                      : SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);

   if(tickValue <= 0.0)
      tickValue = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE);

   if(tickSize > 0.0 && tickValue > 0.0)
     {
      double ticks = priceDiff / tickSize;
      outMoneyPL   = ticks * tickValue * lotSize;
      return MathIsValidNumber(outMoneyPL);
     }

   return false;
  }

//+------------------------------------------------------------------+
//| Calculate planned monetary risk for one trade from entry to SL   |
//+------------------------------------------------------------------+
bool CRiskManager::CalculatePlannedTradeRisk(const ENUM_SIGNAL_DIRECTION direction,
                                             const double lotSize,
                                             const double entryPrice,
                                             const double stopLoss,
                                             double &outRiskMoney) const
  {
   outRiskMoney = 0.0;

   double plAtSL = 0.0;
   if(!CalculateMonetaryPL(direction, lotSize, entryPrice, stopLoss, plAtSL))
      return false;

   if(plAtSL >= 0.0)
      return false; // SL must produce a loss

   //--- Include optional estimated round-trip commission in planned risk
   double commission = m_commissionPerLotRoundTrip * lotSize;
   outRiskMoney      = MathAbs(plAtSL) + commission;
   return (outRiskMoney > 0.0 && MathIsValidNumber(outRiskMoney));
  }

//+------------------------------------------------------------------+
//| Evaluate group risk and consecutive-loss lock atomically         |
//+------------------------------------------------------------------+
bool CRiskManager::EvaluateOpportunityRisk(const ENUM_SIGNAL_DIRECTION direction,
                                           const double requestedLotPerTrade,
                                           const int tradesPerOpportunity,
                                           const double &entryPrices[],
                                           const double stopLoss,
                                           const int currentConsecutiveLosses,
                                           const bool isStoppedByLossLimit,
                                           SGroupRiskCheck &outResult) const
  {
   outResult.approved              = false;
   outResult.normalizedLotPerTrade = 0.0;
   outResult.singleTradeRiskMoney  = 0.0;
   outResult.totalGroupRiskMoney   = 0.0;
   outResult.rejectReason          = "";

   if(isStoppedByLossLimit || currentConsecutiveLosses >= m_maxConsecutiveLosses)
     {
      outResult.rejectReason = "Trading stopped after " + IntegerToString(currentConsecutiveLosses) +
                               " consecutive losing groups (manual restart required)";
      return false;
     }

   if(tradesPerOpportunity <= 0 || ArraySize(entryPrices) != tradesPerOpportunity)
     {
      outResult.rejectReason = "Invalid trade count or entry price array for opportunity";
      return false;
     }

   double normLot = 0.0;
   string lotReason = "";
   if(!ValidateAndNormalizeLot(requestedLotPerTrade, normLot, lotReason))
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
         outResult.rejectReason = "Failed to calculate monetary risk for simulated trade #" + IntegerToString(i + 1);
         return false;
        }
      if(i == 0)
         firstRisk = tradeRisk;
      totalRisk += tradeRisk;
     }

   outResult.normalizedLotPerTrade = normLot;
   outResult.singleTradeRiskMoney  = firstRisk;
   outResult.totalGroupRiskMoney   = totalRisk;

   if(m_enableMaxGroupRisk)
     {
      if(!MathIsValidNumber(m_maxGroupRiskMoney) || m_maxGroupRiskMoney <= 0.0)
        {
         outResult.rejectReason = "MaximumGroupRiskMoney is enabled but configured <= 0";
         return false;
        }

      if(totalRisk > m_maxGroupRiskMoney + 1e-8)
        {
         outResult.rejectReason = "Planned group risk (" + DoubleToString(totalRisk, 2) + " " +
                                  AccountInfoString(ACCOUNT_CURRENCY) + ") exceeds cap (" +
                                  DoubleToString(m_maxGroupRiskMoney, 2) + ")";
         return false;
        }
     }

   outResult.approved = true;
   return true;
  }

#endif // __RISK_MANAGER_MQH__
//+------------------------------------------------------------------+
