//+------------------------------------------------------------------+
//|                                      TradeTransactionManager.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Real-time OnTradeTransaction deal/commission/swap/close sync   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_TRADE_TRANSACTION_MANAGER_MQH__
#define __P4_TRADE_TRANSACTION_MANAGER_MQH__

#include "..\Execution\IExecutionEngine.mqh"

//+------------------------------------------------------------------+
class CTradeTransactionManager
  {
private:
   string   m_symbol;
   long     m_magicNumber;
   ulong    m_processedDeals[];

   bool     WasDealProcessed(const ulong dealTicket) const;
   void     MarkDealProcessed(const ulong dealTicket);
   bool     AggregatePositionDeals(const ulong posId,
                                   datetime &outCloseTime,
                                   double &outClosePrice,
                                   double &outGrossPL,
                                   double &outCommission,
                                   double &outSwap,
                                   string &outReason,
                                   ulong &outCloseDealId) const;

public:
            CTradeTransactionManager(void);

   void     Init(const string symbol, const long magicNumber);

   bool     ProcessTransaction(const MqlTradeTransaction &trans,
                               const MqlTradeRequest &request,
                               const MqlTradeResult &result,
                               IExecutionEngine &engine,
                               SManagedTrade &outClosedTrade,
                               bool &outTradeClosed);
  };

//+------------------------------------------------------------------+
CTradeTransactionManager::CTradeTransactionManager(void)
   : m_symbol(""),
     m_magicNumber(0)
  {
   ArrayResize(m_processedDeals, 0);
  }

//+------------------------------------------------------------------+
void CTradeTransactionManager::Init(const string symbol, const long magicNumber)
  {
   m_symbol      = symbol;
   m_magicNumber = magicNumber;
   ArrayResize(m_processedDeals, 0);
  }

//+------------------------------------------------------------------+
bool CTradeTransactionManager::WasDealProcessed(const ulong dealTicket) const
  {
   for(int i = ArraySize(m_processedDeals) - 1; i >= 0; i--)
     {
      if(m_processedDeals[i] == dealTicket)
         return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
void CTradeTransactionManager::MarkDealProcessed(const ulong dealTicket)
  {
   if(dealTicket == 0 || WasDealProcessed(dealTicket))
      return;
   int n = ArraySize(m_processedDeals);
   if(n >= 512)
     {
      for(int i = 0; i < n - 1; i++)
         m_processedDeals[i] = m_processedDeals[i + 1];
      m_processedDeals[n - 1] = dealTicket;
      return;
     }
   ArrayResize(m_processedDeals, n + 1);
   m_processedDeals[n] = dealTicket;
  }

//+------------------------------------------------------------------+
bool CTradeTransactionManager::AggregatePositionDeals(const ulong posId,
                                                      datetime &outCloseTime,
                                                      double &outClosePrice,
                                                      double &outGrossPL,
                                                      double &outCommission,
                                                      double &outSwap,
                                                      string &outReason,
                                                      ulong &outCloseDealId) const
  {
   outCloseTime   = TimeCurrent();
   outClosePrice  = 0.0;
   outGrossPL     = 0.0;
   outCommission  = 0.0;
   outSwap        = 0.0;
   outReason      = "MANUAL";
   outCloseDealId = 0;

   if(posId == 0 || !HistorySelectByPosition(posId))
      return false;

   double sumProfit = 0.0;
   double sumComm   = 0.0;
   double sumSwap   = 0.0;
   bool   foundOut  = false;

   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
     {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;

      sumProfit += HistoryDealGetDouble(dTicket, DEAL_PROFIT);
      sumComm   += HistoryDealGetDouble(dTicket, DEAL_COMMISSION);
      sumSwap   += HistoryDealGetDouble(dTicket, DEAL_SWAP);

      long entryType = HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_OUT_BY || entryType == DEAL_ENTRY_INOUT)
        {
         foundOut       = true;
         outCloseTime   = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);
         outClosePrice  = HistoryDealGetDouble(dTicket, DEAL_PRICE);
         outCloseDealId = dTicket;

         long rsn = HistoryDealGetInteger(dTicket, DEAL_REASON);
         if(rsn == DEAL_REASON_SL)      outReason = "SL";
         else if(rsn == DEAL_REASON_TP) outReason = "TP";
         else if(rsn == DEAL_REASON_SO) outReason = "STOP_OUT";
         else                           outReason = "MANUAL";
        }
     }

   outGrossPL    = sumProfit;
   outCommission = -sumComm; // Positive cost convention
   outSwap       = sumSwap;
   return foundOut;
  }

//+------------------------------------------------------------------+
bool CTradeTransactionManager::ProcessTransaction(const MqlTradeTransaction &trans,
                                                  const MqlTradeRequest &request,
                                                  const MqlTradeResult &result,
                                                  IExecutionEngine &engine,
                                                  SManagedTrade &outClosedTrade,
                                                  bool &outTradeClosed)
  {
   outTradeClosed = false;
   ResetManagedTrade(outClosedTrade);

   if(!engine.IsBrokerExecution())
      return true;

   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0)
      return true;

   if(WasDealProcessed(trans.deal))
      return true;

   if(!HistoryDealSelect(trans.deal))
      return false;

   string dealSym  = HistoryDealGetString(trans.deal, DEAL_SYMBOL);
   long dealMagic  = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   if(dealSym != m_symbol || dealMagic != m_magicNumber)
      return true;

   MarkDealProcessed(trans.deal);

   long entryType = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   ulong posId    = (ulong)HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
   if(posId == 0) posId = trans.position;

   //--- Entry deal: update entry commission/fill info if tracked
   if(entryType == DEAL_ENTRY_IN)
     {
      SManagedTrade existing;
      if(engine.FindOpenTradeByPositionId(posId, existing))
        {
         double entryComm = HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);
         if(entryComm != 0.0)
           {
            existing.commission = MathMax(existing.commission, -entryComm);
            engine.UpdateOpenTradeByPositionId(existing);
           }
        }
      return true;
     }

   //--- Exit deal: finalize closed tracked position if fully closed on broker side
   if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_OUT_BY || entryType == DEAL_ENTRY_INOUT)
     {
      //--- Check if position still partially remains open on broker (R5)
      if(posId > 0 && PositionSelectByTicket(posId))
        {
         SManagedTrade partial;
         if(engine.FindOpenTradeByPositionId(posId, partial))
           {
            double newVol = PositionGetDouble(POSITION_VOLUME);
            if(newVol < partial.lotSize - 1e-6)
               partial.partialClosedVolume += (partial.lotSize - newVol);
            partial.partialRealizedPL += HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
            partial.lotSize = newVol;
            engine.UpdateOpenTradeByPositionId(partial);
           }
         return true;
        }

      int openCnt = engine.GetOpenTradeCount();
      for(int i = 0; i < openCnt; i++)
        {
         SManagedTrade tr;
         if(!engine.GetOpenTrade(i, tr)) continue;
         if(tr.brokerPositionId != posId) continue;

         datetime cTime = 0; double cPx = 0.0, gross = 0.0, comm = 0.0, swp = 0.0;
         string rsn = ""; ulong closeDealId = trans.deal;
         AggregatePositionDeals(posId, cTime, cPx, gross, comm, swp, rsn, closeDealId);

         SManagedTrade removed;
         if(engine.RemoveOpenTradeByIndex(i, removed))
           {
            removed.isOpen            = false;
            removed.closeTime         = (cTime > 0) ? cTime : TimeCurrent();
            removed.closePrice        = (cPx > 0.0) ? cPx : HistoryDealGetDouble(trans.deal, DEAL_PRICE);
            removed.closeReason       = rsn;
            removed.grossPL           = gross;
            removed.commission        = comm;
            removed.swap              = swp;
            removed.netPL             = gross - comm + swp;
            removed.brokerCloseDealId = closeDealId;
            removed.floatingPL        = 0.0;

            outClosedTrade = removed;
            outTradeClosed = true;
           }
         break;
        }
     }

   return true;
  }

#endif // __P4_TRADE_TRANSACTION_MANAGER_MQH__
//+------------------------------------------------------------------+
