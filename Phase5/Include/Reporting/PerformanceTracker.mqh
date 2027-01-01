//+------------------------------------------------------------------+
//|                                           PerformanceTracker.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Dual drawdown (floating & closed), swap, comm & reconciliation |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_PERFORMANCE_TRACKER_MQH__
#define __P4_PERFORMANCE_TRACKER_MQH__

#include "..\Trading\TradeGroupManager.mqh"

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
   double                totalSwap;
   double                peakEquityPL;
   double                maxDrawdownMoney;
   double                peakClosedPL;
   double                maxClosedDrawdownMoney;
   ENUM_SIGNAL_DIRECTION lastSignalDirection;
   datetime              lastSignalTime;
   string                lastRejectionReason;
  };

//+------------------------------------------------------------------+
struct SExecutionSummary
  {
   int                   totalOrdersAttempted;
   int                   filledOrders;
   int                   rejectedOrders;
   int                   partialFillCount;
   datetime              lastOrderTime;
   datetime              lastFillTime;
   double                avgAbsSlippagePts;
   double                medianAbsSlippagePts;
   double                p90AbsSlippagePts;
   double                p95AbsSlippagePts;
   double                maxAbsSlippagePts;
   int                   favorableSlippageCount;
   int                   adverseSlippageCount;
   double                avgLatencyMs;
   int                   externalStopModCount;
   int                   partialCloseCount;
  };

//+------------------------------------------------------------------+
class CPerformanceTracker
  {
private:
   SPerformanceStats m_stats;
   SExecutionSummary m_exec;
   double            m_reconciledGroupNetPL;
   double            m_absSlipSamples[];
   double            m_latencySumMs;

   double            CalcPercentile(const double &sorted[], const double pct) const;

public:
                     CPerformanceTracker(void);

   void              Reset(void);
   void              SetStats(const SPerformanceStats &stats);
   void              GetStats(SPerformanceStats &outStats) const { outStats = m_stats; }
   void              GetExecutionSummary(SExecutionSummary &outExec);

   void              RecordSignalSeen(const ENUM_SIGNAL_DIRECTION direction, const datetime signalTime);
   void              RecordOpportunityAccepted(void);
   void              RecordOpportunityRejected(const string reason);
   void              RecordTradeClosed(const SManagedTrade &trade);
   void              RecordGroupFinalized(const SOpportunityGroup &grp);
   void              UpdateEquityDrawdown(const double currentFloatingPL);
   void              RecordExecutionFill(const SExecutionTradeFill &fill, const datetime execTime);
   void              IncrementExternalStopMod(void) { m_exec.externalStopModCount++; }
   void              IncrementPartialCloseCount(void) { m_exec.partialCloseCount++; }

   double            GetReconciledGroupNetPL(void) const { return m_reconciledGroupNetPL; }
   void              SetReconciledGroupNetPL(const double val) { m_reconciledGroupNetPL = val; }
  };

//+------------------------------------------------------------------+
CPerformanceTracker::CPerformanceTracker(void)
  {
   Reset();
  }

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
   m_stats.totalSwap                = 0.0;
   m_stats.peakEquityPL             = 0.0;
   m_stats.maxDrawdownMoney         = 0.0;
   m_stats.peakClosedPL             = 0.0;
   m_stats.maxClosedDrawdownMoney   = 0.0;
   m_stats.lastSignalDirection      = SIGNAL_NONE;
   m_stats.lastSignalTime           = 0;
   m_stats.lastRejectionReason      = "None";
   m_reconciledGroupNetPL           = 0.0;

   m_exec.totalOrdersAttempted      = 0;
   m_exec.filledOrders              = 0;
   m_exec.rejectedOrders            = 0;
   m_exec.partialFillCount          = 0;
   m_exec.lastOrderTime             = 0;
   m_exec.lastFillTime              = 0;
   m_exec.avgAbsSlippagePts         = 0.0;
   m_exec.medianAbsSlippagePts      = 0.0;
   m_exec.p90AbsSlippagePts         = 0.0;
   m_exec.p95AbsSlippagePts         = 0.0;
   m_exec.maxAbsSlippagePts         = 0.0;
   m_exec.favorableSlippageCount    = 0;
   m_exec.adverseSlippageCount      = 0;
   m_exec.avgLatencyMs              = 0.0;
   m_exec.externalStopModCount      = 0;
   m_exec.partialCloseCount         = 0;
   m_latencySumMs                   = 0.0;
   ArrayResize(m_absSlipSamples, 0);
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::SetStats(const SPerformanceStats &stats)
  {
   m_stats = stats;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordSignalSeen(const ENUM_SIGNAL_DIRECTION direction, const datetime signalTime)
  {
   m_stats.totalOpportunities++;
   m_stats.lastSignalDirection = direction;
   m_stats.lastSignalTime      = signalTime;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordOpportunityAccepted(void)
  {
   m_stats.acceptedOpportunities++;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordOpportunityRejected(const string reason)
  {
   m_stats.rejectedOpportunities++;
   if(reason != "")
      m_stats.lastRejectionReason = reason;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordTradeClosed(const SManagedTrade &trade)
  {
   m_stats.closedSimulatedPositions++;
   m_stats.totalRealizedGrossPL += trade.grossPL;
   m_stats.totalCommission      += trade.commission;
   m_stats.totalSwap            += trade.swap;
   m_stats.totalRealizedNetPL   += trade.netPL;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordGroupFinalized(const SOpportunityGroup &grp)
  {
   m_reconciledGroupNetPL += grp.actualGroupNetPL;
   if(grp.resultClass == GROUP_WIN)
      m_stats.winningOpportunities++;
   else if(grp.resultClass == GROUP_LOSS)
      m_stats.losingOpportunities++;
   else if(grp.resultClass == GROUP_BREAKEVEN)
      m_stats.breakevenOpportunities++;

   if(m_stats.totalRealizedNetPL > m_stats.peakClosedPL)
      m_stats.peakClosedPL = m_stats.totalRealizedNetPL;
   double closedDD = m_stats.peakClosedPL - m_stats.totalRealizedNetPL;
   if(closedDD > m_stats.maxClosedDrawdownMoney)
      m_stats.maxClosedDrawdownMoney = closedDD;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::UpdateEquityDrawdown(const double currentFloatingPL)
  {
   double equityPL = m_stats.totalRealizedNetPL + currentFloatingPL;
   if(equityPL > m_stats.peakEquityPL)
      m_stats.peakEquityPL = equityPL;
   double dd = m_stats.peakEquityPL - equityPL;
   if(dd > m_stats.maxDrawdownMoney)
      m_stats.maxDrawdownMoney = dd;
  }

//+------------------------------------------------------------------+
double CPerformanceTracker::CalcPercentile(const double &sorted[], const double pct) const
  {
   int n = ArraySize(sorted);
   if(n <= 0) return 0.0;
   double idx = (n - 1) * pct;
   int lo = (int)MathFloor(idx);
   int hi = (int)MathCeil(idx);
   if(lo == hi) return sorted[lo];
   return sorted[lo] + (idx - lo) * (sorted[hi] - sorted[lo]);
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::RecordExecutionFill(const SExecutionTradeFill &fill, const datetime execTime)
  {
   m_exec.totalOrdersAttempted++;
   m_exec.lastOrderTime = execTime;

   if(!fill.success)
     {
      m_exec.rejectedOrders++;
      return;
     }

   m_exec.filledOrders++;
   m_exec.lastFillTime = execTime;
   if(fill.isPartialFill)
      m_exec.partialFillCount++;

   if(fill.signedSlippagePoints > 0.0001)
      m_exec.favorableSlippageCount++;
   else if(fill.signedSlippagePoints < -0.0001)
      m_exec.adverseSlippageCount++;

   int n = ArraySize(m_absSlipSamples);
   ArrayResize(m_absSlipSamples, n + 1);
   m_absSlipSamples[n] = fill.absSlippagePoints;

   m_latencySumMs += fill.totalLatencyMs;
   m_exec.avgLatencyMs = (m_exec.filledOrders > 0) ? (m_latencySumMs / m_exec.filledOrders) : 0.0;
  }

//+------------------------------------------------------------------+
void CPerformanceTracker::GetExecutionSummary(SExecutionSummary &outExec)
  {
   int n = ArraySize(m_absSlipSamples);
   if(n > 0)
     {
      double sorted[];
      ArrayResize(sorted, n);
      double sum = 0.0;
      for(int i = 0; i < n; i++)
        {
         sorted[i] = m_absSlipSamples[i];
         sum += sorted[i];
        }
      ArraySort(sorted);
      m_exec.avgAbsSlippagePts    = sum / n;
      m_exec.medianAbsSlippagePts = CalcPercentile(sorted, 0.50);
      m_exec.p90AbsSlippagePts    = CalcPercentile(sorted, 0.90);
      m_exec.p95AbsSlippagePts    = CalcPercentile(sorted, 0.95);
      m_exec.maxAbsSlippagePts    = sorted[n - 1];
     }
   outExec = m_exec;
  }

#endif // __P4_PERFORMANCE_TRACKER_MQH__
//+------------------------------------------------------------------+
