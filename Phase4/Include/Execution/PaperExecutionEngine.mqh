//+------------------------------------------------------------------+
//|                                         PaperExecutionEngine.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Internal paper-trading simulator (ZERO real broker order calls)|
//|   Supports SL/TP monitoring, rollover swap, basket/manual closes |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_PAPER_EXECUTION_ENGINE_MQH__
#define __P4_PAPER_EXECUTION_ENGINE_MQH__

#include "IExecutionEngine.mqh"

//+------------------------------------------------------------------+
class CPaperExecutionEngine : public IExecutionEngine
  {
private:
   string         m_symbol;
   long           m_magicNumber;
   long           m_nextTradeId;
   double         m_commissionPerLotRoundTrip;
   SManagedTrade  m_openTrades[];

   int            ServerDayIndex(const datetime tm) const { return (int)(tm / 86400); }

public:
                  CPaperExecutionEngine(void);
                 ~CPaperExecutionEngine(void) {}

   void           Init(const string symbol,
                       const long magicNumber,
                       const double commissionPerLotRoundTrip = 7.0,
                       const long nextTradeId = 1);

   virtual ENUM_EXECUTION_MODE GetMode(void) const { return EXEC_PAPER_TRADING; }
   virtual bool   IsBrokerExecution(void) const { return false; }

   virtual long   GetNextTradeId(void) const { return m_nextTradeId; }
   virtual void   SetNextTradeId(const long nextId) { m_nextTradeId = MathMax(1, nextId); }

   virtual int    GetOpenTradeCount(void) const { return ArraySize(m_openTrades); }
   virtual bool   GetOpenTrade(const int index, SManagedTrade &outTrade) const;
   virtual bool   FindOpenTradeByPositionId(const ulong posId, SManagedTrade &outTrade) const;

   virtual double GetTotalFloatingPL(void) const;
   virtual double GetTotalOpenSLRiskMoney(const CRiskManager &riskMgr) const;

   virtual void   ClearOpenTrades(void) { ArrayResize(m_openTrades, 0); }
   virtual bool   RestoreOpenTrade(const SManagedTrade &trade);
   virtual bool   RemoveOpenTradeByIndex(const int index, SManagedTrade &outRemoved);
   virtual bool   UpdateOpenTradeByPositionId(const SManagedTrade &updated);

   //--- Legacy Phase 3 uniform-lot convenience wrapper
   bool           OpenSimulatedGroup(const long groupId,
                                     const ENUM_SIGNAL_DIRECTION direction,
                                     const int tradeCount,
                                     const double lotSize,
                                     const double &entryPrices[],
                                     const double stopLoss,
                                     const double &takeProfits[],
                                     const datetime openTime,
                                     const double spreadPoints,
                                     long &outCreatedTradeIds[],
                                     string &outError);

   virtual bool   OpenGroup(const long groupId,
                            const ENUM_SIGNAL_DIRECTION direction,
                            const int tradeCount,
                            const double &lots[],
                            const double &entryPrices[],
                            const double stopLoss,
                            const double &takeProfits[],
                            const datetime openTime,
                            const double spreadPoints,
                            const string &comments[],
                            SExecutionGroupResult &outResult,
                            long &outCreatedTradeIds[],
                            string &outError);

   virtual bool   CloseTradeByIndex(const int index,
                                    const string closeReason,
                                    const CRiskManager &riskMgr,
                                    SManagedTrade &outClosedTrade,
                                    string &outError);

   virtual bool   CloseGroup(const long groupId,
                             const string closeReason,
                             const CRiskManager &riskMgr,
                             SManagedTrade &outClosedTrades[],
                             string &outError);

   virtual bool   CloseAllOpenTrades(const string closeReason,
                                     const CRiskManager &riskMgr,
                                     SManagedTrade &outClosedTrades[],
                                     string &outError);

   virtual void   ProcessTick(const MqlTick &tick,
                              const CRiskManager &riskMgr,
                              SManagedTrade &outClosedTrades[]);
  };

//+------------------------------------------------------------------+
CPaperExecutionEngine::CPaperExecutionEngine(void)
   : m_symbol(""),
     m_magicNumber(0),
     m_nextTradeId(1),
     m_commissionPerLotRoundTrip(7.0)
  {
   ArrayResize(m_openTrades, 0);
  }

//+------------------------------------------------------------------+
void CPaperExecutionEngine::Init(const string symbol,
                                 const long magicNumber,
                                 const double commissionPerLotRoundTrip,
                                 const long nextTradeId)
  {
   m_symbol                    = symbol;
   m_magicNumber               = magicNumber;
   m_commissionPerLotRoundTrip = MathMax(0.0, commissionPerLotRoundTrip);
   m_nextTradeId               = MathMax(1, nextTradeId);
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::GetOpenTrade(const int index, SManagedTrade &outTrade) const
  {
   if(index < 0 || index >= ArraySize(m_openTrades))
      return false;
   outTrade = m_openTrades[index];
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::FindOpenTradeByPositionId(const ulong posId, SManagedTrade &outTrade) const
  {
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      if(m_openTrades[i].brokerPositionId == posId || (ulong)m_openTrades[i].tradeId == posId)
        {
         outTrade = m_openTrades[i];
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
double CPaperExecutionEngine::GetTotalFloatingPL(void) const
  {
   double total = 0.0;
   for(int i = 0; i < ArraySize(m_openTrades); i++)
      total += m_openTrades[i].floatingPL;
   return total;
  }

//+------------------------------------------------------------------+
double CPaperExecutionEngine::GetTotalOpenSLRiskMoney(const CRiskManager &riskMgr) const
  {
   double totalRisk = 0.0;
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      double trRisk = 0.0;
      if(riskMgr.CalculatePlannedTradeRisk(m_openTrades[i].direction,
                                           m_openTrades[i].lotSize,
                                           m_openTrades[i].entryPrice,
                                           m_openTrades[i].stopLoss,
                                           trRisk))
         totalRisk += trRisk;
     }
   return totalRisk;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::RestoreOpenTrade(const SManagedTrade &trade)
  {
   if(!trade.isOpen || trade.tradeId <= 0 || trade.groupId <= 0 || trade.lotSize <= 0.0)
      return false;

   int n = ArraySize(m_openTrades);
   ArrayResize(m_openTrades, n + 1);
   m_openTrades[n] = trade;

   if(trade.tradeId >= m_nextTradeId)
      m_nextTradeId = trade.tradeId + 1;
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::RemoveOpenTradeByIndex(const int index, SManagedTrade &outRemoved)
  {
   int n = ArraySize(m_openTrades);
   if(index < 0 || index >= n)
      return false;
   outRemoved = m_openTrades[index];
   for(int i = index; i < n - 1; i++)
      m_openTrades[i] = m_openTrades[i + 1];
   ArrayResize(m_openTrades, n - 1);
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::UpdateOpenTradeByPositionId(const SManagedTrade &updated)
  {
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      if(m_openTrades[i].tradeId == updated.tradeId)
        {
         m_openTrades[i] = updated;
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::OpenSimulatedGroup(const long groupId,
                                                 const ENUM_SIGNAL_DIRECTION direction,
                                                 const int tradeCount,
                                                 const double lotSize,
                                                 const double &entryPrices[],
                                                 const double stopLoss,
                                                 const double &takeProfits[],
                                                 const datetime openTime,
                                                 const double spreadPoints,
                                                 long &outCreatedTradeIds[],
                                                 string &outError)
  {
   double lots[];
   string comments[];
   ArrayResize(lots, tradeCount);
   ArrayResize(comments, tradeCount);
   for(int i = 0; i < tradeCount; i++)
     {
      lots[i]     = lotSize;
      comments[i] = "G" + IntegerToString(groupId) + "_T" + IntegerToString(i + 1);
     }
   SExecutionGroupResult dummyRes;
   return OpenGroup(groupId, direction, tradeCount, lots, entryPrices, stopLoss, takeProfits,
                    openTime, spreadPoints, comments, dummyRes, outCreatedTradeIds, outError);
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::OpenGroup(const long groupId,
                                      const ENUM_SIGNAL_DIRECTION direction,
                                      const int tradeCount,
                                      const double &lots[],
                                      const double &entryPrices[],
                                      const double stopLoss,
                                      const double &takeProfits[],
                                      const datetime openTime,
                                      const double spreadPoints,
                                      const string &comments[],
                                      SExecutionGroupResult &outResult,
                                      long &outCreatedTradeIds[],
                                      string &outError)
  {
   ResetExecutionGroupResult(outResult);
   outError = "";
   ArrayResize(outCreatedTradeIds, 0);

   if(groupId <= 0 || (direction != SIGNAL_BUY && direction != SIGNAL_SELL) ||
      tradeCount <= 0 || tradeCount > P4_MAX_GROUP_TRADES || stopLoss <= 0.0 || openTime <= 0)
     {
      outError = "Invalid parameters passed to PaperExecutionEngine::OpenGroup";
      outResult.errorMessage = outError;
      return false;
     }

   if(ArraySize(lots) != tradeCount || ArraySize(entryPrices) != tradeCount || ArraySize(takeProfits) != tradeCount)
     {
      outError = "Mismatched array sizes in PaperExecutionEngine::OpenGroup";
      outResult.errorMessage = outError;
      return false;
     }

   outResult.requestedCount = tradeCount;

   SManagedTrade pending[];
   ArrayResize(pending, tradeCount);
   ArrayResize(outCreatedTradeIds, tradeCount);

   long tentativeId = m_nextTradeId;
   int  dayIdx      = ServerDayIndex(openTime);

   for(int i = 0; i < tradeCount; i++)
     {
      if(!MathIsValidNumber(lots[i]) || lots[i] <= 0.0 ||
         !MathIsValidNumber(entryPrices[i]) || entryPrices[i] <= 0.0)
        {
         outError = "Invalid lot or entry price for paper trade #" + IntegerToString(i + 1);
         outResult.errorMessage = outError;
         ArrayResize(outCreatedTradeIds, 0);
         return false;
        }

      //--- Note: QuickScalping baskets may pass takeProfits[i] == 0.0 when using net basket TP
      bool hasTP = (takeProfits[i] > 0.0);
      if(direction == SIGNAL_BUY)
        {
         if(!(stopLoss < entryPrices[i]) || (hasTP && !(entryPrices[i] < takeProfits[i])))
           {
            outError = "Inconsistent BUY levels (SL < Entry [< TP] violated)";
            outResult.errorMessage = outError;
            ArrayResize(outCreatedTradeIds, 0);
            return false;
           }
        }
      else
        {
         if(!(entryPrices[i] < stopLoss) || (hasTP && !(takeProfits[i] < entryPrices[i])))
           {
            outError = "Inconsistent SELL levels ([TP <] Entry < SL violated)";
            outResult.errorMessage = outError;
            ArrayResize(outCreatedTradeIds, 0);
            return false;
           }
        }

      ResetManagedTrade(pending[i]);
      pending[i].tradeId           = tentativeId;
      pending[i].groupId           = groupId;
      pending[i].tradeIndexInGroup = i;
      pending[i].magicNumber       = m_magicNumber;
      pending[i].isBrokerOrder     = false;
      pending[i].orderComment      = (ArraySize(comments) == tradeCount) ? comments[i] : "";
      pending[i].direction         = direction;
      pending[i].lotSize           = lots[i];
      pending[i].entryPrice        = entryPrices[i];
      pending[i].stopLoss          = stopLoss;
      pending[i].takeProfit        = takeProfits[i];
      pending[i].openTime          = openTime;
      pending[i].lastSwapDayIndex  = dayIdx;
      pending[i].entrySpreadPoints = MathMax(0.0, spreadPoints);
      pending[i].commission        = m_commissionPerLotRoundTrip * lots[i];
      pending[i].swap              = 0.0;
      pending[i].isOpen            = true;
      pending[i].floatingPL        = -pending[i].commission;

      outCreatedTradeIds[i]          = tentativeId;
      outResult.fills[i].success     = true;
      outResult.fills[i].tradeId     = tentativeId;
      outResult.fills[i].groupId     = groupId;
      outResult.fills[i].tradeIndexInGroup = i;
      outResult.fills[i].requestedLot = lots[i];
      outResult.fills[i].filledLot   = lots[i];
      outResult.fills[i].fillPrice   = entryPrices[i];
      outResult.fills[i].stopLoss    = stopLoss;
      outResult.fills[i].takeProfit  = takeProfits[i];
      outResult.fills[i].openTime    = openTime;
      outResult.fills[i].spreadPoints = spreadPoints;
      outResult.fills[i].commission  = pending[i].commission;

      tentativeId++;
     }

   int existing = ArraySize(m_openTrades);
   ArrayResize(m_openTrades, existing + tradeCount);
   for(int i = 0; i < tradeCount; i++)
      m_openTrades[existing + i] = pending[i];

   m_nextTradeId         = tentativeId;
   outResult.filledCount  = tradeCount;
   outResult.allSucceeded = true;
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::CloseTradeByIndex(const int index,
                                              const string closeReason,
                                              const CRiskManager &riskMgr,
                                              SManagedTrade &outClosedTrade,
                                              string &outError)
  {
   outError = "";
   ResetManagedTrade(outClosedTrade);

   int n = ArraySize(m_openTrades);
   if(index < 0 || index >= n)
     {
      outError = "Invalid trade index in PaperExecutionEngine::CloseTradeByIndex";
      return false;
     }

   MqlTick tick;
   if(!SymbolInfoTick(m_symbol, tick) || tick.bid <= 0.0 || tick.ask <= 0.0)
     {
      outError = "No valid market tick to close simulated trade";
      return false;
     }

   SManagedTrade trade = m_openTrades[index];
   double rawExit   = (trade.direction == SIGNAL_BUY) ? tick.bid : tick.ask;
   double exitPrice = riskMgr.ApplyExitSlippage(trade.direction, rawExit);

   double gross = 0.0;
   riskMgr.CalculateMonetaryPL(trade.direction, trade.lotSize, trade.entryPrice, exitPrice, gross);

   trade.isOpen      = false;
   trade.closeTime   = (tick.time > 0) ? tick.time : TimeCurrent();
   trade.closePrice  = exitPrice;
   trade.closeReason = (closeReason == "") ? "MANUAL" : closeReason;
   trade.grossPL     = gross;
   trade.netPL       = gross - trade.commission + trade.swap;
   trade.floatingPL  = 0.0;

   outClosedTrade = trade;

   for(int i = index; i < n - 1; i++)
      m_openTrades[i] = m_openTrades[i + 1];
   ArrayResize(m_openTrades, n - 1);
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::CloseGroup(const long groupId,
                                       const string closeReason,
                                       const CRiskManager &riskMgr,
                                       SManagedTrade &outClosedTrades[],
                                       string &outError)
  {
   outError = "";
   ArrayResize(outClosedTrades, 0);

   for(int i = ArraySize(m_openTrades) - 1; i >= 0; i--)
     {
      if(m_openTrades[i].groupId != groupId)
         continue;
      SManagedTrade closed;
      string err = "";
      if(!CloseTradeByIndex(i, closeReason, riskMgr, closed, err))
        {
         outError = err;
         return false;
        }
      int c = ArraySize(outClosedTrades);
      ArrayResize(outClosedTrades, c + 1);
      outClosedTrades[c] = closed;
     }
   return true;
  }

//+------------------------------------------------------------------+
bool CPaperExecutionEngine::CloseAllOpenTrades(const string closeReason,
                                               const CRiskManager &riskMgr,
                                               SManagedTrade &outClosedTrades[],
                                               string &outError)
  {
   outError = "";
   ArrayResize(outClosedTrades, 0);

   while(ArraySize(m_openTrades) > 0)
     {
      SManagedTrade closed;
      string err = "";
      if(!CloseTradeByIndex(ArraySize(m_openTrades) - 1, closeReason, riskMgr, closed, err))
        {
         outError = err;
         return false;
        }
      int c = ArraySize(outClosedTrades);
      ArrayResize(outClosedTrades, c + 1);
      outClosedTrades[c] = closed;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Monitor simulated trades every tick                              |
//| Conservative tie-breaker: evaluates SL strictly before TP.       |
//+------------------------------------------------------------------+
void CPaperExecutionEngine::ProcessTick(const MqlTick &tick,
                                        const CRiskManager &riskMgr,
                                        SManagedTrade &outClosedTrades[])
  {
   ArrayResize(outClosedTrades, 0);

   int count = ArraySize(m_openTrades);
   if(count == 0 || tick.bid <= 0.0 || tick.ask <= 0.0)
      return;

   int currentDayIdx = ServerDayIndex(tick.time);

   SManagedTrade remaining[];
   ArrayResize(remaining, 0);

   for(int i = 0; i < count; i++)
     {
      SManagedTrade trade = m_openTrades[i];
      if(!trade.isOpen)
         continue;

      while(trade.lastSwapDayIndex < currentDayIdx)
        {
         trade.lastSwapDayIndex++;
         datetime rolloverDt = (datetime)((long)trade.lastSwapDayIndex * 86400);
         trade.swap += riskMgr.CalculateDailyRolloverSwap(trade.direction, trade.lotSize, rolloverDt);
        }

      bool   hitSL     = false;
      bool   hitTP     = false;
      double exitPrice = 0.0;
      double markPrice = (trade.direction == SIGNAL_BUY) ? tick.bid : tick.ask;
      bool   hasTP     = (trade.takeProfit > 0.0);

      if(trade.direction == SIGNAL_BUY)
        {
         if(tick.bid <= trade.stopLoss)
           {
            hitSL     = true;
            exitPrice = riskMgr.ApplyExitSlippage(trade.direction, trade.stopLoss);
           }
         else if(hasTP && tick.bid >= trade.takeProfit)
           {
            hitTP     = true;
            exitPrice = riskMgr.ApplyExitSlippage(trade.direction, trade.takeProfit);
           }
        }
      else if(trade.direction == SIGNAL_SELL)
        {
         if(tick.ask >= trade.stopLoss)
           {
            hitSL     = true;
            exitPrice = riskMgr.ApplyExitSlippage(trade.direction, trade.stopLoss);
           }
         else if(hasTP && tick.ask <= trade.takeProfit)
           {
            hitTP     = true;
            exitPrice = riskMgr.ApplyExitSlippage(trade.direction, trade.takeProfit);
           }
        }

      if(hitSL || hitTP)
        {
         double gross = 0.0;
         riskMgr.CalculateMonetaryPL(trade.direction, trade.lotSize, trade.entryPrice, exitPrice, gross);

         trade.isOpen      = false;
         trade.closeTime   = tick.time;
         trade.closePrice  = exitPrice;
         trade.closeReason = hitSL ? "SL" : "TP";
         trade.grossPL     = gross;
         trade.netPL       = gross - trade.commission + trade.swap;
         trade.floatingPL  = 0.0;

         int c = ArraySize(outClosedTrades);
         ArrayResize(outClosedTrades, c + 1);
         outClosedTrades[c] = trade;
        }
      else
        {
         double floatingGross = 0.0;
         if(riskMgr.CalculateMonetaryPL(trade.direction, trade.lotSize, trade.entryPrice, markPrice, floatingGross))
            trade.floatingPL = floatingGross - trade.commission + trade.swap;

         int r = ArraySize(remaining);
         ArrayResize(remaining, r + 1);
         remaining[r] = trade;
        }
     }

   int remCount = ArraySize(remaining);
   ArrayResize(m_openTrades, remCount);
   for(int i = 0; i < remCount; i++)
      m_openTrades[i] = remaining[i];
  }

#endif // __P4_PAPER_EXECUTION_ENGINE_MQH__
//+------------------------------------------------------------------+
