//+------------------------------------------------------------------+
//|                                            TradeGroupManager.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   Opportunity-group tracking, diagnostics & loss-streak guard    |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __TRADE_GROUP_MANAGER_MQH__
#define __TRADE_GROUP_MANAGER_MQH__

#include "PaperTradingEngine.mqh"

#define MAX_GROUP_TRADES 16

//+------------------------------------------------------------------+
//| Opportunity group classification                                 |
//+------------------------------------------------------------------+
enum ENUM_GROUP_RESULT
  {
   GROUP_PENDING   = 0,
   GROUP_WIN       = 1,
   GROUP_LOSS      = 2,
   GROUP_BREAKEVEN = 3,
   GROUP_REJECTED  = 4
  };

//+------------------------------------------------------------------+
//| Convert group result enum to string                              |
//+------------------------------------------------------------------+
string GroupResultToString(const ENUM_GROUP_RESULT res)
  {
   switch(res)
     {
      case GROUP_PENDING:   return "PENDING";
      case GROUP_WIN:       return "WIN";
      case GROUP_LOSS:      return "LOSS";
      case GROUP_BREAKEVEN: return "BREAKEVEN";
      case GROUP_REJECTED:  return "REJECTED";
     }
   return "UNKNOWN";
  }

//+------------------------------------------------------------------+
//| Complete record for one crossover opportunity (3-trade group)    |
//+------------------------------------------------------------------+
struct SOpportunityGroup
  {
   long                  opportunityId;
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalCandleTime;
   datetime              entryTime;
   double                emaValue;
   double                previousEMA;
   double                previousClose;
   double                latestClose;
   double                crossoverHigh;
   double                crossoverLow;
   double                crossoverBody;
   double                bodyToRangeRatio;
   string                prevCandleDir;
   double                atr14;
   double                atrRelRatio;
   double                emaSlopeN;
   double                m15Close;
   double                m15EMA50;
   double                h1Close;
   double                h1EMA50;
   double                dynamicBuffer;
   double                stopLoss;
   int                   expectedTradeCount;
   long                  tradeIds[MAX_GROUP_TRADES];
   double                entryPrices[MAX_GROUP_TRADES];
   double                takeProfits[MAX_GROUP_TRADES];
   double                lotSizes[MAX_GROUP_TRADES];
   double                plannedGroupRisk;
   double                actualGroupGrossPL;
   double                actualGroupNetPL;
   datetime              closeTime;
   int                   closedTradesCount;
   ENUM_GROUP_RESULT     resultClass;
   int                   consecutiveLossCountAfter;
   string                rejectionReason;
  };

//+------------------------------------------------------------------+
//| Class CTradeGroupManager                                         |
//| Manages 3-trade groups, finalization, and loss-streak stopping.  |
//+------------------------------------------------------------------+
class CTradeGroupManager
  {
private:
   long              m_nextOpportunityId;
   int               m_maxConsecutiveLosses;
   int               m_consecutiveLosingGroups;
   bool              m_isStoppedByLossLimit;
   SOpportunityGroup m_pendingGroups[];

   void              ResetGroupStruct(SOpportunityGroup &grp) const;

public:
                     CTradeGroupManager(void);

   void              Init(const int maxConsecutiveLosses,
                          const long nextOpportunityId = 1,
                          const int consecutiveLosses = 0,
                          const bool isStopped = false);

   long              GetNextOpportunityId(void) const { return m_nextOpportunityId; }
   long              AllocateOpportunityId(void) { return m_nextOpportunityId++; }
   void              SetNextOpportunityId(const long nextId) { m_nextOpportunityId = MathMax(1, nextId); }

   int               GetConsecutiveLosingGroups(void) const { return m_consecutiveLosingGroups; }
   int               GetMaxConsecutiveLosingGroups(void) const { return m_maxConsecutiveLosses; }
   bool              IsStoppedByLossLimit(void) const { return m_isStoppedByLossLimit; }
   int               GetPendingGroupCount(void) const { return ArraySize(m_pendingGroups); }
   bool              GetPendingGroup(const int index, SOpportunityGroup &outGroup) const;

   void              ManualResetStopState(void);
   void              ClearPendingGroups(void) { ArrayResize(m_pendingGroups, 0); }
   bool              RestorePendingGroup(const SOpportunityGroup &grp);
   bool              RegisterActiveGroup(const SOpportunityGroup &grp);

   void              BuildRejectedGroup(const long opportunityId,
                                        const SCrossoverSignal &sig,
                                        const double atr14,
                                        const double atrRelRatio,
                                        const double emaSlopeN,
                                        const double m15Close,
                                        const double m15EMA50,
                                        const double h1Close,
                                        const double h1EMA50,
                                        const double dynamicBuffer,
                                        const double stopLoss,
                                        const double plannedGroupRisk,
                                        const string reason,
                                        SOpportunityGroup &outGroup) const;

   bool              OnTradeClosed(const SSimTrade &closedTrade,
                                   SOpportunityGroup &outFinalizedGroup,
                                   bool &outDidFinalize,
                                   bool &outTriggeredStop);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CTradeGroupManager::CTradeGroupManager(void)
   : m_nextOpportunityId(1),
     m_maxConsecutiveLosses(3),
     m_consecutiveLosingGroups(0),
     m_isStoppedByLossLimit(false)
  {
   ArrayResize(m_pendingGroups, 0);
  }

//+------------------------------------------------------------------+
//| Initialize group manager                                         |
//+------------------------------------------------------------------+
void CTradeGroupManager::Init(const int maxConsecutiveLosses,
                              const long nextOpportunityId,
                              const int consecutiveLosses,
                              const bool isStopped)
  {
   m_maxConsecutiveLosses    = MathMax(1, maxConsecutiveLosses);
   m_nextOpportunityId       = MathMax(1, nextOpportunityId);
   m_consecutiveLosingGroups = MathMax(0, consecutiveLosses);
   m_isStoppedByLossLimit    = isStopped || (m_consecutiveLosingGroups >= m_maxConsecutiveLosses);
  }

//+------------------------------------------------------------------+
//| Reset group structure                                            |
//+------------------------------------------------------------------+
void CTradeGroupManager::ResetGroupStruct(SOpportunityGroup &grp) const
  {
   grp.opportunityId             = 0;
   grp.direction                 = SIGNAL_NONE;
   grp.signalCandleTime          = 0;
   grp.entryTime                 = 0;
   grp.emaValue                  = 0.0;
   grp.previousEMA               = 0.0;
   grp.previousClose             = 0.0;
   grp.latestClose               = 0.0;
   grp.crossoverHigh             = 0.0;
   grp.crossoverLow              = 0.0;
   grp.crossoverBody             = 0.0;
   grp.bodyToRangeRatio          = 0.0;
   grp.prevCandleDir             = "";
   grp.atr14                     = 0.0;
   grp.atrRelRatio               = 0.0;
   grp.emaSlopeN                 = 0.0;
   grp.m15Close                  = 0.0;
   grp.m15EMA50                  = 0.0;
   grp.h1Close                   = 0.0;
   grp.h1EMA50                   = 0.0;
   grp.dynamicBuffer             = 0.0;
   grp.stopLoss                  = 0.0;
   grp.expectedTradeCount        = 0;
   grp.plannedGroupRisk          = 0.0;
   grp.actualGroupGrossPL        = 0.0;
   grp.actualGroupNetPL          = 0.0;
   grp.closeTime                 = 0;
   grp.closedTradesCount         = 0;
   grp.resultClass               = GROUP_PENDING;
   grp.consecutiveLossCountAfter = 0;
   grp.rejectionReason           = "";

   for(int i = 0; i < MAX_GROUP_TRADES; i++)
     {
      grp.tradeIds[i]    = 0;
      grp.entryPrices[i] = 0.0;
      grp.takeProfits[i] = 0.0;
      grp.lotSizes[i]    = 0.0;
     }
  }

//+------------------------------------------------------------------+
//| Retrieve pending group by index                                  |
//+------------------------------------------------------------------+
bool CTradeGroupManager::GetPendingGroup(const int index, SOpportunityGroup &outGroup) const
  {
   if(index < 0 || index >= ArraySize(m_pendingGroups))
      return false;
   outGroup = m_pendingGroups[index];
   return true;
  }

//+------------------------------------------------------------------+
//| Manual reset of consecutive-loss stop state                      |
//+------------------------------------------------------------------+
void CTradeGroupManager::ManualResetStopState(void)
  {
   m_consecutiveLosingGroups = 0;
   m_isStoppedByLossLimit    = false;
  }

//+------------------------------------------------------------------+
//| Restore a pending group after terminal restart                   |
//+------------------------------------------------------------------+
bool CTradeGroupManager::RestorePendingGroup(const SOpportunityGroup &grp)
  {
   if(grp.opportunityId <= 0 || grp.expectedTradeCount <= 0)
      return false;

   int n = ArraySize(m_pendingGroups);
   ArrayResize(m_pendingGroups, n + 1);
   m_pendingGroups[n] = grp;

   if(grp.opportunityId >= m_nextOpportunityId)
      m_nextOpportunityId = grp.opportunityId + 1;
   return true;
  }

//+------------------------------------------------------------------+
//| Register an accepted active group                                |
//+------------------------------------------------------------------+
bool CTradeGroupManager::RegisterActiveGroup(const SOpportunityGroup &grp)
  {
   if(grp.opportunityId <= 0 || grp.expectedTradeCount <= 0 || grp.expectedTradeCount > MAX_GROUP_TRADES)
      return false;

   int n = ArraySize(m_pendingGroups);
   ArrayResize(m_pendingGroups, n + 1);
   m_pendingGroups[n] = grp;
   return true;
  }

//+------------------------------------------------------------------+
//| Populate a rejected opportunity record                           |
//+------------------------------------------------------------------+
void CTradeGroupManager::BuildRejectedGroup(const long opportunityId,
                                            const SCrossoverSignal &sig,
                                            const double atr14,
                                            const double atrRelRatio,
                                            const double emaSlopeN,
                                            const double m15Close,
                                            const double m15EMA50,
                                            const double h1Close,
                                            const double h1EMA50,
                                            const double dynamicBuffer,
                                            const double stopLoss,
                                            const double plannedGroupRisk,
                                            const string reason,
                                            SOpportunityGroup &outGroup) const
  {
   ResetGroupStruct(outGroup);
   outGroup.opportunityId             = opportunityId;
   outGroup.direction                 = sig.direction;
   outGroup.signalCandleTime          = sig.signalCandleTime;
   outGroup.emaValue                  = sig.latestEMA;
   outGroup.previousEMA               = sig.previousEMA;
   outGroup.previousClose             = sig.previousClose;
   outGroup.latestClose               = sig.latestClose;
   outGroup.crossoverHigh             = sig.crossoverHigh;
   outGroup.crossoverLow              = sig.crossoverLow;
   outGroup.crossoverBody             = sig.crossoverBody;
   outGroup.bodyToRangeRatio          = sig.bodyToRangeRatio;
   outGroup.prevCandleDir             = sig.prevCandleDir;
   outGroup.atr14                     = atr14;
   outGroup.atrRelRatio               = atrRelRatio;
   outGroup.emaSlopeN                 = emaSlopeN;
   outGroup.m15Close                  = m15Close;
   outGroup.m15EMA50                  = m15EMA50;
   outGroup.h1Close                   = h1Close;
   outGroup.h1EMA50                   = h1EMA50;
   outGroup.dynamicBuffer             = dynamicBuffer;
   outGroup.stopLoss                  = stopLoss;
   outGroup.plannedGroupRisk          = plannedGroupRisk;
   outGroup.resultClass               = GROUP_REJECTED;
   outGroup.consecutiveLossCountAfter = m_consecutiveLosingGroups;
   outGroup.rejectionReason           = reason;
  }

//+------------------------------------------------------------------+
//| Update group with closed trade; finalize once all trades close   |
//+------------------------------------------------------------------+
bool CTradeGroupManager::OnTradeClosed(const SSimTrade &closedTrade,
                                       SOpportunityGroup &outFinalizedGroup,
                                       bool &outDidFinalize,
                                       bool &outTriggeredStop)
  {
   outDidFinalize   = false;
   outTriggeredStop = false;
   ResetGroupStruct(outFinalizedGroup);

   int count = ArraySize(m_pendingGroups);
   int matchIdx = -1;
   for(int i = 0; i < count; i++)
     {
      if(m_pendingGroups[i].opportunityId == closedTrade.groupId)
        {
         matchIdx = i;
         break;
        }
     }

   if(matchIdx < 0)
      return false;

   m_pendingGroups[matchIdx].actualGroupGrossPL += closedTrade.grossPL;
   m_pendingGroups[matchIdx].actualGroupNetPL   += closedTrade.netPL;
   m_pendingGroups[matchIdx].closedTradesCount++;
   if(closedTrade.closeTime > m_pendingGroups[matchIdx].closeTime)
      m_pendingGroups[matchIdx].closeTime = closedTrade.closeTime;

   if(m_pendingGroups[matchIdx].closedTradesCount < m_pendingGroups[matchIdx].expectedTradeCount)
      return true;

   double netPL    = m_pendingGroups[matchIdx].actualGroupNetPL;
   const double eps = 1e-8;
   bool wasStopped  = m_isStoppedByLossLimit;

   if(netPL < -eps)
     {
      m_pendingGroups[matchIdx].resultClass = GROUP_LOSS;
      if(!wasStopped)
        {
         m_consecutiveLosingGroups++;
         if(m_consecutiveLosingGroups >= m_maxConsecutiveLosses)
           {
            m_isStoppedByLossLimit = true;
            outTriggeredStop       = true;
           }
        }
     }
   else if(netPL > eps)
     {
      m_pendingGroups[matchIdx].resultClass = GROUP_WIN;
      if(!wasStopped)
         m_consecutiveLosingGroups = 0;
     }
   else
     {
      m_pendingGroups[matchIdx].resultClass = GROUP_BREAKEVEN;
     }

   m_pendingGroups[matchIdx].consecutiveLossCountAfter = m_consecutiveLosingGroups;
   outFinalizedGroup = m_pendingGroups[matchIdx];
   outDidFinalize    = true;

   for(int j = matchIdx; j < count - 1; j++)
      m_pendingGroups[j] = m_pendingGroups[j + 1];
   ArrayResize(m_pendingGroups, count - 1);

   return true;
  }

#endif // __TRADE_GROUP_MANAGER_MQH__
//+------------------------------------------------------------------+
