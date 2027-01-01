//+------------------------------------------------------------------+
//|                                                MarginManager.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Aggregate OrderCalcMargin() preflight & free-margin safety     |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_MARGIN_MANAGER_MQH__
#define __P4_MARGIN_MANAGER_MQH__

#include "..\Execution\ExecutionTypes.mqh"

//+------------------------------------------------------------------+
struct SMarginCheckResult
  {
   bool     approved;
   double   requiredBatchMargin;
   double   currentFreeMargin;
   double   projectedFreeMargin;
   double   requiredSafetyReserve;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
void ResetMarginCheckResult(SMarginCheckResult &r)
  {
   r.approved              = false;
   r.requiredBatchMargin   = 0.0;
   r.currentFreeMargin     = 0.0;
   r.projectedFreeMargin   = 0.0;
   r.requiredSafetyReserve = 0.0;
   r.rejectReason          = "";
  }

//+------------------------------------------------------------------+
class CMarginManager
  {
private:
   string   m_symbol;
   double   m_minFreeMarginReserveMoney;
   double   m_minFreeMarginReservePctOfEquity;

public:
            CMarginManager(void);

   void     Init(const string symbol,
                 const double minFreeMarginReserveMoney = 50.0,
                 const double minFreeMarginReservePctOfEquity = 10.0);

   //--- Pure budget evaluator (for unit testing + live check reuse)
   bool     EvaluateMarginBudget(const double batchRequiredMargin,
                                 const double currentFreeMargin,
                                 const double accountEquity,
                                 SMarginCheckResult &outResult) const;

   //--- Calculate margin for one proposed order using MT5 OrderCalcMargin()
   bool     CalculateTradeMargin(const ENUM_SIGNAL_DIRECTION direction,
                                 const double lotSize,
                                 const double price,
                                 double &outMargin) const;

   //--- Preflight an entire group or batch of trades
   bool     CheckBatchMargin(const ENUM_SIGNAL_DIRECTION direction,
                             const double &lotSizes[],
                             const int tradeCount,
                             const double entryPriceHint,
                             SMarginCheckResult &outResult) const;

   bool     CheckUniformBatchMargin(const ENUM_SIGNAL_DIRECTION direction,
                                    const double lotPerTrade,
                                    const int tradeCount,
                                    const double entryPriceHint,
                                    SMarginCheckResult &outResult) const;
  };

//+------------------------------------------------------------------+
CMarginManager::CMarginManager(void)
   : m_symbol(""),
     m_minFreeMarginReserveMoney(50.0),
     m_minFreeMarginReservePctOfEquity(10.0)
  {
  }

//+------------------------------------------------------------------+
void CMarginManager::Init(const string symbol,
                          const double minFreeMarginReserveMoney,
                          const double minFreeMarginReservePctOfEquity)
  {
   m_symbol                          = symbol;
   m_minFreeMarginReserveMoney       = MathMax(0.0, minFreeMarginReserveMoney);
   m_minFreeMarginReservePctOfEquity = MathMax(0.0, minFreeMarginReservePctOfEquity);
  }

//+------------------------------------------------------------------+
bool CMarginManager::EvaluateMarginBudget(const double batchRequiredMargin,
                                          const double currentFreeMargin,
                                          const double accountEquity,
                                          SMarginCheckResult &outResult) const
  {
   ResetMarginCheckResult(outResult);
   outResult.requiredBatchMargin = batchRequiredMargin;
   outResult.currentFreeMargin   = currentFreeMargin;

   if(!MathIsValidNumber(batchRequiredMargin) || batchRequiredMargin < 0.0 ||
      !MathIsValidNumber(currentFreeMargin) || !MathIsValidNumber(accountEquity))
     {
      outResult.rejectReason = "Invalid margin or equity figures";
      return false;
     }

   double pctReserve = (accountEquity > 0.0)
                       ? (accountEquity * (m_minFreeMarginReservePctOfEquity / 100.0))
                       : 0.0;
   double reserve    = MathMax(m_minFreeMarginReserveMoney, pctReserve);
   double projected  = currentFreeMargin - batchRequiredMargin;

   outResult.requiredSafetyReserve = reserve;
   outResult.projectedFreeMargin   = projected;

   if(currentFreeMargin <= 0.0 || batchRequiredMargin > currentFreeMargin)
     {
      outResult.rejectReason = "Insufficient free margin: required=$" +
                               DoubleToString(batchRequiredMargin, 2) +
                               " > free=$" + DoubleToString(currentFreeMargin, 2);
      return false;
     }

   if(projected + 1e-8 < reserve)
     {
      outResult.rejectReason = "Post-trade free margin ($" + DoubleToString(projected, 2) +
                               ") breaches safety reserve ($" + DoubleToString(reserve, 2) + ")";
      return false;
     }

   outResult.approved = true;
   return true;
  }

//+------------------------------------------------------------------+
bool CMarginManager::CalculateTradeMargin(const ENUM_SIGNAL_DIRECTION direction,
                                          const double lotSize,
                                          const double price,
                                          double &outMargin) const
  {
   outMargin = 0.0;
   if((direction != SIGNAL_BUY && direction != SIGNAL_SELL) || lotSize <= 0.0 || price <= 0.0)
      return false;

   ENUM_ORDER_TYPE orderType = (direction == SIGNAL_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double margin = 0.0;
   if(!OrderCalcMargin(orderType, m_symbol, lotSize, price, margin))
      return false;

   if(!MathIsValidNumber(margin) || margin < 0.0)
      return false;

   outMargin = margin;
   return true;
  }

//+------------------------------------------------------------------+
bool CMarginManager::CheckBatchMargin(const ENUM_SIGNAL_DIRECTION direction,
                                      const double &lotSizes[],
                                      const int tradeCount,
                                      const double entryPriceHint,
                                      SMarginCheckResult &outResult) const
  {
   ResetMarginCheckResult(outResult);
   if(tradeCount <= 0 || ArraySize(lotSizes) < tradeCount)
     {
      outResult.rejectReason = "Invalid trade count or lot array size in CheckBatchMargin";
      return false;
     }

   double refPrice = entryPriceHint;
   if(refPrice <= 0.0)
      refPrice = (direction == SIGNAL_BUY)
                 ? SymbolInfoDouble(m_symbol, SYMBOL_ASK)
                 : SymbolInfoDouble(m_symbol, SYMBOL_BID);

   double totalMargin = 0.0;
   for(int i = 0; i < tradeCount; i++)
     {
      double m = 0.0;
      if(!CalculateTradeMargin(direction, lotSizes[i], refPrice, m))
        {
         outResult.rejectReason = "OrderCalcMargin failed for trade #" + IntegerToString(i + 1) +
                                  " (Error=" + IntegerToString(GetLastError()) + ")";
         return false;
        }
      totalMargin += m;
     }

   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);

   return EvaluateMarginBudget(totalMargin, freeMargin, equity, outResult);
  }

//+------------------------------------------------------------------+
bool CMarginManager::CheckUniformBatchMargin(const ENUM_SIGNAL_DIRECTION direction,
                                             const double lotPerTrade,
                                             const int tradeCount,
                                             const double entryPriceHint,
                                             SMarginCheckResult &outResult) const
  {
   if(tradeCount <= 0 || tradeCount > P4_MAX_GROUP_TRADES)
     {
      ResetMarginCheckResult(outResult);
      outResult.rejectReason = "Trade count out of bounds (" + IntegerToString(tradeCount) + ")";
      return false;
     }

   double lots[];
   ArrayResize(lots, tradeCount);
   for(int i = 0; i < tradeCount; i++)
      lots[i] = lotPerTrade;

   return CheckBatchMargin(direction, lots, tradeCount, entryPriceHint, outResult);
  }

#endif // __P4_MARGIN_MANAGER_MQH__
//+------------------------------------------------------------------+
