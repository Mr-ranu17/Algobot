//+------------------------------------------------------------------+
//|                                           PaperTradingEngine.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|    Internal simulated trade execution + optional BE after TP1    |
//|    STRICT RULE: NO real broker OrderSend / CTrade calls          |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __PAPER_TRADING_ENGINE_MQH__
#define __PAPER_TRADING_ENGINE_MQH__

#include "CrossoverSignal.mqh"
#include "RiskManager.mqh"

//+------------------------------------------------------------------+
//| Simulated trade record                                           |
//+------------------------------------------------------------------+
struct SSimTrade
  {
   long                  tradeId;
   long                  groupId;
   int                   tradeIndexInGroup;
   ENUM_SIGNAL_DIRECTION direction;
   double                lotSize;
   double                entryPrice;
   double                stopLoss;
   double                takeProfit;
   datetime              openTime;
   double                entrySpreadPoints;
   double                commission;
   bool                  isOpen;
   datetime              closeTime;
   double                closePrice;
   string                closeReason;         // "SL" or "TP"
   double                grossPL;
   double                netPL;
   double                floatingPL;
  };

//+------------------------------------------------------------------+
//| Class CPaperTradingEngine                                        |
//| Simulates order opening, tick monitoring, SL/TP & optional BE.   |
//+------------------------------------------------------------------+
class CPaperTradingEngine
  {
private:
   string      m_symbol;
   long        m_nextTradeId;
   double      m_commissionPerLotRoundTrip;
   bool        m_moveToBreakevenAfterTP1;
   SSimTrade   m_openTrades[];

   void        ResetTradeStruct(SSimTrade &trade) const;

public:
               CPaperTradingEngine(void);

   void        Init(const string symbol,
                    const double commissionPerLotRoundTrip = 0.0,
                    const long nextTradeId = 1,
                    const bool moveToBreakevenAfterTP1 = false);

   long        GetNextTradeId(void) const { return m_nextTradeId; }
   void        SetNextTradeId(const long nextId) { m_nextTradeId = MathMax(1, nextId); }

   int         GetOpenTradeCount(void) const { return ArraySize(m_openTrades); }
   bool        GetOpenTrade(const int index, SSimTrade &outTrade) const;
   double      GetTotalFloatingPL(void) const;

   void        ClearOpenTrades(void) { ArrayResize(m_openTrades, 0); }
   bool        RestoreOpenTrade(const SSimTrade &trade);

   bool        OpenSimulatedGroup(const long groupId,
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

   void        ProcessTick(const MqlTick &tick,
                           const CRiskManager &riskMgr,
                           SSimTrade &outClosedTrades[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPaperTradingEngine::CPaperTradingEngine(void)
   : m_symbol(""),
     m_nextTradeId(1),
     m_commissionPerLotRoundTrip(0.0),
     m_moveToBreakevenAfterTP1(false)
  {
   ArrayResize(m_openTrades, 0);
  }

//+------------------------------------------------------------------+
//| Initialize paper trading engine                                  |
//+------------------------------------------------------------------+
void CPaperTradingEngine::Init(const string symbol,
                               const double commissionPerLotRoundTrip,
                               const long nextTradeId,
                               const bool moveToBreakevenAfterTP1)
  {
   m_symbol                    = symbol;
   m_commissionPerLotRoundTrip = MathMax(0.0, commissionPerLotRoundTrip);
   m_nextTradeId               = MathMax(1, nextTradeId);
   m_moveToBreakevenAfterTP1   = moveToBreakevenAfterTP1;
  }

//+------------------------------------------------------------------+
//| Reset simulated trade structure                                  |
//+------------------------------------------------------------------+
void CPaperTradingEngine::ResetTradeStruct(SSimTrade &trade) const
  {
   trade.tradeId           = 0;
   trade.groupId           = 0;
   trade.tradeIndexInGroup = 0;
   trade.direction         = SIGNAL_NONE;
   trade.lotSize           = 0.0;
   trade.entryPrice        = 0.0;
   trade.stopLoss          = 0.0;
   trade.takeProfit        = 0.0;
   trade.openTime          = 0;
   trade.entrySpreadPoints = 0.0;
   trade.commission        = 0.0;
   trade.isOpen            = false;
   trade.closeTime         = 0;
   trade.closePrice        = 0.0;
   trade.closeReason       = "";
   trade.grossPL           = 0.0;
   trade.netPL             = 0.0;
   trade.floatingPL        = 0.0;
  }

//+------------------------------------------------------------------+
//| Retrieve open trade by index                                     |
//+------------------------------------------------------------------+
bool CPaperTradingEngine::GetOpenTrade(const int index, SSimTrade &outTrade) const
  {
   if(index < 0 || index >= ArraySize(m_openTrades))
      return false;
   outTrade = m_openTrades[index];
   return true;
  }

//+------------------------------------------------------------------+
//| Sum floating P/L across all currently open simulated positions   |
//+------------------------------------------------------------------+
double CPaperTradingEngine::GetTotalFloatingPL(void) const
  {
   double total = 0.0;
   int count = ArraySize(m_openTrades);
   for(int i = 0; i < count; i++)
      total += m_openTrades[i].floatingPL;
   return total;
  }

//+------------------------------------------------------------------+
//| Restore an open simulated trade after terminal restart           |
//+------------------------------------------------------------------+
bool CPaperTradingEngine::RestoreOpenTrade(const SSimTrade &trade)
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
//| Open N simulated trades atomically for one opportunity group     |
//+------------------------------------------------------------------+
bool CPaperTradingEngine::OpenSimulatedGroup(const long groupId,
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
   outError = "";
   ArrayResize(outCreatedTradeIds, 0);

   if(groupId <= 0 || (direction != SIGNAL_BUY && direction != SIGNAL_SELL) ||
      tradeCount <= 0 || lotSize <= 0.0 || stopLoss <= 0.0 || openTime <= 0)
     {
      outError = "Invalid parameters passed to OpenSimulatedGroup";
      return false;
     }

   if(ArraySize(entryPrices) != tradeCount || ArraySize(takeProfits) != tradeCount)
     {
      outError = "Mismatched entry/TP array sizes in OpenSimulatedGroup";
      return false;
     }

   SSimTrade pending[];
   ArrayResize(pending, tradeCount);
   ArrayResize(outCreatedTradeIds, tradeCount);

   long tentativeId = m_nextTradeId;
   for(int i = 0; i < tradeCount; i++)
     {
      if(!MathIsValidNumber(entryPrices[i]) || entryPrices[i] <= 0.0 ||
         !MathIsValidNumber(takeProfits[i]) || takeProfits[i] <= 0.0)
        {
         outError = "Invalid entry or TP price for trade index " + IntegerToString(i);
         ArrayResize(outCreatedTradeIds, 0);
         return false;
        }

      if(direction == SIGNAL_BUY && !(stopLoss < entryPrices[i] && entryPrices[i] < takeProfits[i]))
        {
         outError = "Inconsistent BUY levels (SL < Entry < TP violated)";
         ArrayResize(outCreatedTradeIds, 0);
         return false;
        }

      if(direction == SIGNAL_SELL && !(takeProfits[i] < entryPrices[i] && entryPrices[i] < stopLoss))
        {
         outError = "Inconsistent SELL levels (TP < Entry < SL violated)";
         ArrayResize(outCreatedTradeIds, 0);
         return false;
        }

      ResetTradeStruct(pending[i]);
      pending[i].tradeId           = tentativeId;
      pending[i].groupId           = groupId;
      pending[i].tradeIndexInGroup = i;
      pending[i].direction         = direction;
      pending[i].lotSize           = lotSize;
      pending[i].entryPrice        = entryPrices[i];
      pending[i].stopLoss          = stopLoss;
      pending[i].takeProfit        = takeProfits[i];
      pending[i].openTime          = openTime;
      pending[i].entrySpreadPoints = MathMax(0.0, spreadPoints);
      pending[i].commission        = m_commissionPerLotRoundTrip * lotSize;
      pending[i].isOpen            = true;
      pending[i].floatingPL        = -pending[i].commission;

      outCreatedTradeIds[i] = tentativeId;
      tentativeId++;
     }

   int existing = ArraySize(m_openTrades);
   ArrayResize(m_openTrades, existing + tradeCount);
   for(int i = 0; i < tradeCount; i++)
      m_openTrades[existing + i] = pending[i];

   m_nextTradeId = tentativeId;
   return true;
  }

//+------------------------------------------------------------------+
//| Monitor open simulated positions on every tick                   |
//| Conservative assumption: SL is checked before TP.                |
//+------------------------------------------------------------------+
void CPaperTradingEngine::ProcessTick(const MqlTick &tick,
                                      const CRiskManager &riskMgr,
                                      SSimTrade &outClosedTrades[])
  {
   ArrayResize(outClosedTrades, 0);

   int count = ArraySize(m_openTrades);
   if(count == 0)
      return;

   if(tick.bid <= 0.0 || tick.ask <= 0.0)
      return;

   SSimTrade remaining[];
   ArrayResize(remaining, 0);

   long beTriggeredGroupIds[];
   ArrayResize(beTriggeredGroupIds, 0);

   for(int i = 0; i < count; i++)
     {
      SSimTrade trade = m_openTrades[i];
      if(!trade.isOpen)
         continue;

      bool   hitSL     = false;
      bool   hitTP     = false;
      double exitPrice = 0.0;
      double markPrice = (trade.direction == SIGNAL_BUY) ? tick.bid : tick.ask;

      if(trade.direction == SIGNAL_BUY)
        {
         if(tick.bid <= trade.stopLoss)
           {
            hitSL     = true;
            exitPrice = trade.stopLoss;
           }
         else if(tick.bid >= trade.takeProfit)
           {
            hitTP     = true;
            exitPrice = trade.takeProfit;
           }
        }
      else if(trade.direction == SIGNAL_SELL)
        {
         if(tick.ask >= trade.stopLoss)
           {
            hitSL     = true;
            exitPrice = trade.stopLoss;
           }
         else if(tick.ask <= trade.takeProfit)
           {
            hitTP     = true;
            exitPrice = trade.takeProfit;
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
         trade.netPL       = gross - trade.commission;
         trade.floatingPL  = 0.0;

         int c = ArraySize(outClosedTrades);
         ArrayResize(outClosedTrades, c + 1);
         outClosedTrades[c] = trade;

         if(hitTP && trade.tradeIndexInGroup == 0 && m_moveToBreakevenAfterTP1)
           {
            int b = ArraySize(beTriggeredGroupIds);
            ArrayResize(beTriggeredGroupIds, b + 1);
            beTriggeredGroupIds[b] = trade.groupId;
           }
        }
      else
        {
         double floatingGross = 0.0;
         if(riskMgr.CalculateMonetaryPL(trade.direction, trade.lotSize, trade.entryPrice, markPrice, floatingGross))
            trade.floatingPL = floatingGross - trade.commission;

         int r = ArraySize(remaining);
         ArrayResize(remaining, r + 1);
         remaining[r] = trade;
        }
     }

   //--- Apply post-TP1 breakeven stop move to remaining open trades in the group
   int beCount  = ArraySize(beTriggeredGroupIds);
   int remCount = ArraySize(remaining);
   if(beCount > 0 && remCount > 0)
     {
      for(int r = 0; r < remCount; r++)
        {
         for(int b = 0; b < beCount; b++)
           {
            if(remaining[r].groupId == beTriggeredGroupIds[b])
              {
               if(remaining[r].direction == SIGNAL_BUY &&
                  remaining[r].entryPrice > remaining[r].stopLoss &&
                  tick.bid > remaining[r].entryPrice)
                  remaining[r].stopLoss = remaining[r].entryPrice;
               else if(remaining[r].direction == SIGNAL_SELL &&
                       remaining[r].entryPrice < remaining[r].stopLoss &&
                       tick.ask < remaining[r].entryPrice)
                  remaining[r].stopLoss = remaining[r].entryPrice;
              }
           }
        }
     }

   ArrayResize(m_openTrades, remCount);
   for(int i = 0; i < remCount; i++)
      m_openTrades[i] = remaining[i];
  }

#endif // __PAPER_TRADING_ENGINE_MQH__
//+------------------------------------------------------------------+
