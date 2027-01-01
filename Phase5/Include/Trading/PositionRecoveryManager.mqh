//+------------------------------------------------------------------+
//|                                      PositionRecoveryManager.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Startup broker reconciliation (PositionsTotal + HistoryDeals)  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_POSITION_RECOVERY_MANAGER_MQH__
#define __P4_POSITION_RECOVERY_MANAGER_MQH__

#include "..\Execution\IExecutionEngine.mqh"
#include "TradeGroupManager.mqh"
#include "OrderMetadata.mqh"

//+------------------------------------------------------------------+
struct SRecoverySummary
  {
   bool     reconciled;
   int      livePositionsMatched;
   int      offlineClosedTradesReconciled;
   int      orphanPositionsAdopted;
   int      groupsFinalizedDuringRecovery;
   string   statusMessage;
  };

//+------------------------------------------------------------------+
class CPositionRecoveryManager
  {
private:
   string   m_symbol;
   long     m_magicNumber;
   bool     m_reconciled;

   bool     QueryClosedPositionDeals(const ulong posId,
                                     datetime &outCloseTime,
                                     double &outClosePrice,
                                     double &outGrossPL,
                                     double &outCommission,
                                     double &outSwap,
                                     string &outReason,
                                     ulong &outCloseDealId) const;

public:
            CPositionRecoveryManager(void);

   void     Init(const string symbol, const long magicNumber);
   bool     IsReconciled(void) const { return m_reconciled; }
   void     MarkUnreconciled(void) { m_reconciled = false; }

   bool     ReconcileStartup(IExecutionEngine &engine,
                             CTradeGroupManager &groups,
                             SManagedTrade &outOfflineClosedTrades[],
                             SOpportunityGroup &outOfflineFinalizedGroups[],
                             bool &outAnyStopTriggered,
                             SRecoverySummary &outSummary);
  };

//+------------------------------------------------------------------+
CPositionRecoveryManager::CPositionRecoveryManager(void)
   : m_symbol(""),
     m_magicNumber(0),
     m_reconciled(false)
  {
  }

//+------------------------------------------------------------------+
void CPositionRecoveryManager::Init(const string symbol, const long magicNumber)
  {
   m_symbol      = symbol;
   m_magicNumber = magicNumber;
   m_reconciled  = false;
  }

//+------------------------------------------------------------------+
bool CPositionRecoveryManager::QueryClosedPositionDeals(const ulong posId,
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
   outReason      = "RECONCILED_OFFLINE";
   outCloseDealId = 0;

   if(posId == 0 || !HistorySelectByPosition(posId))
      return false;

   double sumProfit = 0.0;
   double sumComm   = 0.0;
   double sumSwap   = 0.0;
   bool   foundOut  = false;

   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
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
   outCommission = -sumComm;
   outSwap       = sumSwap;
   return foundOut;
  }

//+------------------------------------------------------------------+
bool CPositionRecoveryManager::ReconcileStartup(IExecutionEngine &engine,
                                                CTradeGroupManager &groups,
                                                SManagedTrade &outOfflineClosedTrades[],
                                                SOpportunityGroup &outOfflineFinalizedGroups[],
                                                bool &outAnyStopTriggered,
                                                SRecoverySummary &outSummary)
  {
   ArrayResize(outOfflineClosedTrades, 0);
   ArrayResize(outOfflineFinalizedGroups, 0);
   outAnyStopTriggered = false;

   outSummary.reconciled                    = false;
   outSummary.livePositionsMatched          = 0;
   outSummary.offlineClosedTradesReconciled = 0;
   outSummary.orphanPositionsAdopted        = 0;
   outSummary.groupsFinalizedDuringRecovery = 0;
   outSummary.statusMessage                 = "";

   if(!engine.IsBrokerExecution())
     {
      m_reconciled                  = true;
      outSummary.reconciled         = true;
      outSummary.livePositionsMatched = engine.GetOpenTradeCount();
      outSummary.statusMessage      = "Paper trading mode reconciled cleanly (" +
                                       IntegerToString(outSummary.livePositionsMatched) + " sim open trades)";
      return true;
     }

   //--- Step 1: Check all persisted open trades against live MT5 PositionsTotal() / PositionSelectByTicket
   for(int i = engine.GetOpenTradeCount() - 1; i >= 0; i--)
     {
      SManagedTrade tr;
      if(!engine.GetOpenTrade(i, tr)) continue;
      if(!tr.isBrokerOrder) continue;

      if(tr.brokerPositionId > 0 && PositionSelectByTicket(tr.brokerPositionId))
        {
         //--- Update live position properties (SL/TP/volume/swap/profit)
         tr.lotSize    = PositionGetDouble(POSITION_VOLUME);
         tr.stopLoss   = PositionGetDouble(POSITION_SL);
         tr.takeProfit = PositionGetDouble(POSITION_TP);
         tr.swap       = PositionGetDouble(POSITION_SWAP);
         tr.floatingPL = PositionGetDouble(POSITION_PROFIT) + tr.swap - tr.commission;
         engine.UpdateOpenTradeByPositionId(tr);
         outSummary.livePositionsMatched++;
        }
      else
        {
         //--- Closed while EA was offline -> reconcile from MT5 history
         datetime cTime = 0; double cPx = 0.0, gross = 0.0, comm = 0.0, swp = 0.0;
         string rsn = ""; ulong closeDealId = 0;
         if(!QueryClosedPositionDeals(tr.brokerPositionId, cTime, cPx, gross, comm, swp, rsn, closeDealId))
           {
            m_reconciled             = false;
            outSummary.statusMessage = "Failed to query history deals for offline-closed position #" +
                                       IntegerToString((long)tr.brokerPositionId);
            return false;
           }

         SManagedTrade removed;
         engine.RemoveOpenTradeByIndex(i, removed);
         removed.isOpen            = false;
         removed.closeTime         = cTime;
         removed.closePrice        = cPx;
         removed.closeReason       = rsn;
         removed.grossPL           = gross;
         removed.commission        = comm;
         removed.swap              = swp;
         removed.netPL             = gross - comm + swp;
         removed.brokerCloseDealId = closeDealId;
         removed.floatingPL        = 0.0;

         int oc = ArraySize(outOfflineClosedTrades);
         ArrayResize(outOfflineClosedTrades, oc + 1);
         outOfflineClosedTrades[oc] = removed;
         outSummary.offlineClosedTradesReconciled++;

         SOpportunityGroup finGrp;
         bool finalized = false, trigStop = false;
         groups.OnTradeClosed(removed, finGrp, finalized, trigStop);
         if(trigStop) outAnyStopTriggered = true;
         if(finalized)
           {
            int fg = ArraySize(outOfflineFinalizedGroups);
            ArrayResize(outOfflineFinalizedGroups, fg + 1);
            outOfflineFinalizedGroups[fg] = finGrp;
            outSummary.groupsFinalizedDuringRecovery++;
           }
        }
     }

   //--- Step 2: Adopt any live broker positions matching our symbol+MagicNumber missing from state.dat
   int posTotal = PositionsTotal();
   for(int i = 0; i < posTotal; i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;

      ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(posId == 0) posId = ticket;

      SManagedTrade existing;
      if(engine.FindOpenTradeByPositionId(posId, existing))
         continue;

      //--- Parse group metadata from comment ("G123_T1" / "B45_T2")
      string comment = PositionGetString(POSITION_COMMENT);
      string prefix = ""; long gid = 0; int tidx = 0;
      if(!ParseGroupOrderComment(comment, prefix, gid, tidx))
        {
         gid  = groups.AllocateOpportunityId();
         tidx = 0;
        }
      else
        {
         groups.SyncNextOpportunityIdMin(gid + 1);
        }

      long posType = PositionGetInteger(POSITION_TYPE);
      ENUM_SIGNAL_DIRECTION dir = (posType == POSITION_TYPE_BUY) ? SIGNAL_BUY : SIGNAL_SELL;

      SManagedTrade adopted;
      ResetManagedTrade(adopted);
      adopted.tradeId           = engine.GetNextTradeId();
      engine.SetNextTradeId(adopted.tradeId + 1);
      adopted.groupId           = gid;
      adopted.tradeIndexInGroup = tidx;
      adopted.magicNumber       = m_magicNumber;
      adopted.isBrokerOrder     = true;
      adopted.brokerPositionId  = posId;
      adopted.orderComment      = comment;
      adopted.direction         = dir;
      adopted.lotSize           = PositionGetDouble(POSITION_VOLUME);
      adopted.entryPrice        = PositionGetDouble(POSITION_PRICE_OPEN);
      adopted.stopLoss          = PositionGetDouble(POSITION_SL);
      adopted.takeProfit        = PositionGetDouble(POSITION_TP);
      adopted.openTime          = (datetime)PositionGetInteger(POSITION_TIME);
      adopted.lastSwapDayIndex  = (int)(adopted.openTime / 86400);
      adopted.swap              = PositionGetDouble(POSITION_SWAP);
      adopted.floatingPL        = PositionGetDouble(POSITION_PROFIT) + adopted.swap;
      adopted.isOpen            = true;

      engine.RestoreOpenTrade(adopted);
      outSummary.orphanPositionsAdopted++;

      //--- Ensure group record exists inside TradeGroupManager
      SOpportunityGroup grp;
      if(!groups.FindPendingGroupById(gid, grp))
        {
         ResetOpportunityGroup(grp);
         grp.opportunityId      = gid;
         grp.magicNumber        = m_magicNumber;
         grp.executionMode      = EXEC_BROKER_ORDERS;
         grp.direction          = dir;
         grp.entryTime          = adopted.openTime;
         grp.signalCandleTime   = adopted.openTime;
         grp.stopLoss           = adopted.stopLoss;
         grp.expectedTradeCount = 1;
         grp.tradeIds[0]        = adopted.tradeId;
         grp.brokerPositionIds[0] = posId;
         grp.entryPrices[0]     = adopted.entryPrice;
         grp.takeProfits[0]     = adopted.takeProfit;
         grp.lotSizes[0]        = adopted.lotSize;
         groups.RestorePendingGroup(grp);
        }
     }

   m_reconciled             = true;
   outSummary.reconciled    = true;
   outSummary.statusMessage = "Broker state reconciled: liveMatched=" + IntegerToString(outSummary.livePositionsMatched) +
                              ", offlineClosed=" + IntegerToString(outSummary.offlineClosedTradesReconciled) +
                              ", adopted=" + IntegerToString(outSummary.orphanPositionsAdopted);
   return true;
  }

#endif // __P4_POSITION_RECOVERY_MANAGER_MQH__
//+------------------------------------------------------------------+
