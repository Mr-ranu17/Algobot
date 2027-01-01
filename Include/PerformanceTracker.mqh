//+------------------------------------------------------------------+
//|                                           PerformanceTracker.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|   Paper-trading statistics, equity drawdown, and reconciliation  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property strict

#ifndef __PERFORMANCE_TRACKER_MQH__
#define __PERFORMANCE_TRACKER_MQH__

#include "TradeGroupManager.mqh"

//+------------------------------------------------------------------+
//| Snapshot of paper-trading performance metrics                    |
//+------------------------------------------------------------------+
struct SPerformanceStats
  {
   int                   totalOpportunities;
   int                   acceptedOpportunities;
   int                   rejectedOpportunities;
   int                   winningOpportunities;
   int                   losingOpportunities;
   int                   breakevenOpportunities;
   int                   closedSimulatedPositions;
   double                totalRealizedGrossPL;
   double                totalRealizedNetPL;
   double                totalCommission;
   double                peakEquityPL;
   double                maxDrawdownMoney;
   ENUM_SIGNAL_DIRECTION lastSignalDirection;
   datetime              lastSignalTime;
   string                lastRejectionReason;
  };

//+------------------------------------------------------------------+
//| Class CPerformanceTracker                                        |
//| Tracks opportunity/trade counts, P/L, drawdown & latest status.  |
//+------------------------------------------------------------------+
class CPerformanceTracker
  {
private:
   SPerformanceStats m_stats;
   double            m_reconciledGroupNetPL;

public:
                     CPerformanceTracker(void);

   void              Reset(void);
   void              SetStats(const SPerformanceStats &stats);
   void              GetStats(SPerformanceStats &outStats) const { outStats = m_stats; }

   void              RecordSignalSeen(const ENUM_SIGNAL_DIRECTION direction, const datetime signalTime);
   void              RecordOpportunityAccepted(void);
   void              RecordOpportunityRejected(const string reason);
   void              RecordTradeClosed(const SSimTrade &trade);
   void              RecordGroupFinalized(const SOpportunityGroup &grp);
   void              UpdateEquityDrawdown(const double currentFloatingPL);

   //--- Reconciliation check between closed trade P/L and closed group P/L
   double            GetReconciledGroupNetPL(void) const { return m_reconciledGroupNetPL; }
   void              SetReconciledGroupNetPL(const double val) { m_reconciledGroupNetPL = val; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPerformanceTracker::CPerformanceTracker(void)
  {
   Reset();
  }

//+------------------------------------------------------------------+
//| Reset all performance statistics                                 |
//+------------------------------------------------------------------+
void CPerformanceTracker::Reset(void)
  {
   m_stats.totalOpportunities       = 0;
   m_stats.acceptedOpportunities    = 0;
   m_stats.rejectedOpportunities    = 0;
   m_stats.winningOpportunities     = 0;
   m_stats.losingOpportunities      = 0;
   m_stats.breakevenOpportunities   = 0;
   m_stats.closedSimulatedPositions = 0;
   m_stats.totalRealizedGrossPL     = 0.0;
   m_stats.totalRealizedNetPL       = 0.0;
   m_stats.totalCommission          = 0.0;
   m_stats.peakEquityPL             = 0.0;
   m_stats.maxDrawdownMoney         = 0.0;
   m_stats.lastSignalDirection      = SIGNAL_NONE;
   m_stats.lastSignalTime           = 0;
   m_stats.lastRejectionReason      = "None";
   m_reconciledGroupNetPL           = 0.0;
  }

//+------------------------------------------------------------------+
//| Restore statistics snapshot                                      |
//+------------------------------------------------------------------+
void CPerformanceTracker::SetStats(const SPerformanceStats &stats)
  {
   m_stats = stats;
  }

//+------------------------------------------------------------------+
//| Record crossover signal detection                                |
//+------------------------------------------------------------------+
void CPerformanceTracker::RecordSignalSeen(const ENUM_SIGNAL_DIRECTION direction, const datetime signalTime)
  {
   m_stats.totalOpportunities++;
   m_stats.lastSignalDirection = direction;
   m_stats.lastSignalTime      = signalTime;
  }

//+------------------------------------------------------------------+
//| Record accepted 3-trade opportunity                              |
//+------------------------------------------------------------------+
void CPerformanceTracker::RecordOpportunityAccepted(void)
  {
   m_stats.acceptedOpportunities++;
  }

//+------------------------------------------------------------------+
//| Record rejected opportunity and reason                           |
//+------------------------------------------------------------------+
void CPerformanceTracker::RecordOpportunityRejected(const string reason)
  {
   m_stats.rejectedOpportunities++;
   m_stats.lastRejectionReason = (reason == "" ? "Unspecified rejection" : reason);
  }

//+------------------------------------------------------------------+
//| Record individual simulated trade closure                        |
//+------------------------------------------------------------------+
void CPerformanceTracker::RecordTradeClosed(const SSimTrade &trade)
  {
   m_stats.closedSimulatedPositions++;
   m_stats.totalRealizedGrossPL += trade.grossPL;
   m_stats.totalRealizedNetPL   += trade.netPL;
   m_stats.totalCommission      += trade.commission;
  }

//+------------------------------------------------------------------+
//| Record completed opportunity group classification                |
//+------------------------------------------------------------------+
void CPerformanceTracker::RecordGroupFinalized(const SOpportunityGroup &grp)
  {
   if(grp.resultClass == GROUP_WIN)
      m_stats.winningOpportunities++;
   else if(grp.resultClass == GROUP_LOSS)
      m_stats.losingOpportunities++;
   else if(grp.resultClass == GROUP_BREAKEVEN)
      m_stats.breakevenOpportunities++;

   m_reconciledGroupNetPL += grp.actualGroupNetPL;
  }

//+------------------------------------------------------------------+
//| Update peak equity and maximum drawdown from realized + floating |
//+------------------------------------------------------------------+
void CPerformanceTracker::UpdateEquityDrawdown(const double currentFloatingPL)
  {
   double equityPL = m_stats.totalRealizedNetPL + currentFloatingPL;
   if(equityPL > m_stats.peakEquityPL)
      m_stats.peakEquityPL = equityPL;

   double drawdown = m_stats.peakEquityPL - equityPL;
   if(drawdown > m_stats.maxDrawdownMoney)
      m_stats.maxDrawdownMoney = drawdown;
  }

#endif // __PERFORMANCE_TRACKER_MQH__
//+------------------------------------------------------------------+
