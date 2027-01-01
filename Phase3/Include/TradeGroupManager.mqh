//+------------------------------------------------------------------+
//|                                            TradeGroupManager.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   Opportunity-group lifecycle, diagnostics & loss-streak guard   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_TRADE_GROUP_MANAGER_MQH__
#define __P3_TRADE_GROUP_MANAGER_MQH__

#include "PaperTradingEngine.mqh"

#define MAX_GROUP_TRADES 16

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
struct SOpportunityGroup
  {
   long                  opportunityId;
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalCandleTime;
   datetime              entryTime;
   bool                  pullbackUsed;
   int                   pullbackBarsWaited;
   double                emaValue;
   double                previousEMA;
   double                previousClose;
   double                latestClose;
   double                crossoverHigh;
   double                crossoverLow;
   double                crossoverBody;
   double                bodyToRangeRatio;
   double                rangeToATRRatio;
   string                prevCandleDir;
   double                atr14;
   double                atrRelRatio;
   double                entryToEMA_ATR;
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
   double                portfolioOpenRiskAtEntry;
   double                actualGroupGrossPL;
   double                actualGroupCommission;
   double                actualGroupSwap;
   double                actualGroupNetPL;
   datetime              closeTime;
   int                   closedTradesCount;
   ENUM_GROUP_RESULT     resultClass;
   int                   consecutiveLossCountAfter;
   string                rejectionReason;
  };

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

   int               CountPendingByDirection(const ENUM_SIGNAL_DIRECTION dir) const;
   double            GetTotalPlannedPendingRisk(void) const;

   void              ManualResetStopState(void);
   void              ClearPendingGroups(void) { ArrayResize(m_pendingGroups, 0); }
   bool              RestorePendingGroup(const SOpportunityGroup &grp);
   bool              RegisterActiveGroup(const SOpportunityGroup &grp);

   void              OnTradeClosed(const SSimTrade &closedTrade,
                                   SOpportunityGroup &outFinalizedGroup,
                                   bool &outGroupFinalized,
                                   bool &outTriggeredStop);
  };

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
void CTradeGroupManager::ResetGroupStruct(SOpportunityGroup &grp) const
  {
   grp.opportunityId             = 0;
   grp.direction                 = SIGNAL_NONE;
   grp.signalCandleTime          = 0;
   grp.entryTime                 = 0;
   grp.pullbackUsed              = false;
   grp.pullbackBarsWaited        = 0;
   grp.emaValue                  = 0.0;
   grp.previousEMA               = 0.0;
   grp.previousClose             = 0.0;
   grp.latestClose               = 0.0;
   grp.crossoverHigh             = 0.0;
   grp.crossoverLow              = 0.0;
   grp.crossoverBody             = 0.0;
   grp.bodyToRangeRatio          = 0.0;
   grp.rangeToATRRatio           = 0.0;
   grp.prevCandleDir             = "";
   grp.atr14                     = 0.0;
   grp.atrRelRatio               = 0.0;
   grp.entryToEMA_ATR            = 0.0;
   grp.emaSlopeN                 = 0.0;
   grp.m15Close                  = 0.0;
   grp.m15EMA50                  = 0.0;
   grp.h1Close                   = 0.0;
   grp.h1EMA50                   = 0.0;
   grp.dynamicBuffer             = 0.0;
   grp.stopLoss                  = 0.0;
   grp.expectedTradeCount        = 0;
   grp.plannedGroupRisk          = 0.0;
   grp.portfolioOpenRiskAtEntry  = 0.0;
   grp.actualGroupGrossPL        = 0.0;
   grp.actualGroupCommission     = 0.0;
   grp.actualGroupSwap           = 0.0;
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
bool CTradeGroupManager::GetPendingGroup(const int index, SOpportunityGroup &outGroup) const
  {
   if(index < 0 || index >= ArraySize(m_pendingGroups))
      return false;
   outGroup = m_pendingGroups[index];
   return true;
  }

//+------------------------------------------------------------------+
int CTradeGroupManager::CountPendingByDirection(const ENUM_SIGNAL_DIRECTION dir) const
  {
   int cnt = 0;
   for(int i = 0; i < ArraySize(m_pendingGroups); i++)
     {
      if(m_pendingGroups[i].direction == dir)
         cnt++;
     }
   return cnt;
  }

//+------------------------------------------------------------------+
double CTradeGroupManager::GetTotalPlannedPendingRisk(void) const
  {
   double sum = 0.0;
   for(int i = 0; i < ArraySize(m_pendingGroups); i++)
      sum += m_pendingGroups[i].plannedGroupRisk;
   return sum;
  }

//+------------------------------------------------------------------+
void CTradeGroupManager::ManualResetStopState(void)
  {
   m_consecutiveLosingGroups = 0;
   m_isStoppedByLossLimit    = false;
  }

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
bool CTradeGroupManager::RegisterActiveGroup(const SOpportunityGroup &grp)
  {
   if(grp.opportunityId <= 0 || grp.expectedTradeCount <= 0 || grp.expectedTradeCount > MAX_GROUP_TRADES)
      return false;

   int n = ArraySize(m_pendingGroups);
   ArrayResize(m_pendingGroups, n + 1);
   m_pendingGroups[n] = grp;
   m_pendingGroups[n].resultClass       = GROUP_PENDING;
   m_pendingGroups[n].closedTradesCount = 0;
   return true;
  }

//+------------------------------------------------------------------+
void CTradeGroupManager::OnTradeClosed(const SSimTrade &closedTrade,
                                       SOpportunityGroup &outFinalizedGroup,
                                       bool &outGroupFinalized,
                                       bool &outTriggeredStop)
  {
   outGroupFinalized = false;
   outTriggeredStop  = false;
   ResetGroupStruct(outFinalizedGroup);

   int count = ArraySize(m_pendingGroups);
   int idx   = -1;
   for(int i = 0; i < count; i++)
     {
      if(m_pendingGroups[i].opportunityId == closedTrade.groupId)
        {
         idx = i;
         break;
        }
     }

   if(idx < 0)
      return;

   m_pendingGroups[idx].actualGroupGrossPL    += closedTrade.grossPL;
   m_pendingGroups[idx].actualGroupCommission += closedTrade.commission;
   m_pendingGroups[idx].actualGroupSwap       += closedTrade.swap;
   m_pendingGroups[idx].actualGroupNetPL      += closedTrade.netPL;
   m_pendingGroups[idx].closedTradesCount++;
   if(closedTrade.closeTime > m_pendingGroups[idx].closeTime)
      m_pendingGroups[idx].closeTime = closedTrade.closeTime;

   if(m_pendingGroups[idx].closedTradesCount >= m_pendingGroups[idx].expectedTradeCount)
     {
      double netPL = m_pendingGroups[idx].actualGroupNetPL;
      if(netPL > 1e-6)
        {
         m_pendingGroups[idx].resultClass = GROUP_WIN;
         if(!m_isStoppedByLossLimit)
            m_consecutiveLosingGroups = 0;
        }
      else if(netPL < -1e-6)
        {
         m_pendingGroups[idx].resultClass = GROUP_LOSS;
         if(!m_isStoppedByLossLimit)
           {
            m_consecutiveLosingGroups++;
            if(m_consecutiveLosingGroups >= m_maxConsecutiveLosses)
              {
               m_isStoppedByLossLimit = true;
               outTriggeredStop       = true;
              }
           }
        }
      else
        {
         m_pendingGroups[idx].resultClass = GROUP_BREAKEVEN;
        }

      m_pendingGroups[idx].consecutiveLossCountAfter = m_consecutiveLosingGroups;
      outFinalizedGroup                              = m_pendingGroups[idx];
      outGroupFinalized                              = true;

      for(int j = idx; j < count - 1; j++)
         m_pendingGroups[j] = m_pendingGroups[j + 1];
      ArrayResize(m_pendingGroups, count - 1);
     }
  }

#endif // __P3_TRADE_GROUP_MANAGER_MQH__
//+------------------------------------------------------------------+
