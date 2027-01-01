//+------------------------------------------------------------------+
//|                                         PortfolioRiskManager.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   Concurrency, portfolio open risk, daily loss & DD protection   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_PORTFOLIO_RISK_MANAGER_MQH__
#define __P3_PORTFOLIO_RISK_MANAGER_MQH__

#include "TradeGroupManager.mqh"

//+------------------------------------------------------------------+
enum ENUM_CONCURRENCY_MODE
  {
   CONCURRENCY_SINGLE_GROUP    = 0, // A: Strictly 1 active group at any time
   CONCURRENCY_DIR_RESTRICTED  = 1, // B: Configurable same-dir & opposite-dir limits
   CONCURRENCY_PORTFOLIO_CAP   = 2  // C: Simultaneous groups up to N & portfolio risk cap
  };

//+------------------------------------------------------------------+
struct SPortfolioCheckResult
  {
   bool     approved;
   double   currentOpenRiskMoney;
   double   projectedOpenRiskMoney;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
class CPortfolioRiskManager
  {
private:
   ENUM_CONCURRENCY_MODE m_mode;
   int                   m_maxSimultaneousGroups;
   int                   m_maxSameDirGroups;
   int                   m_maxOppositeDirGroups;

   bool                  m_enablePortfolioRiskCap;
   double                m_maxPortfolioOpenRiskMoney;

   bool                  m_enableMaxCandleRisk;
   double                m_maxCandleRiskMoney;

   bool                  m_enableMaxDailyLoss;
   double                m_maxDailyLossMoney;

   bool                  m_enableMaxAccountDD;
   double                m_maxAccountDDMoney;

   int                   m_currentDayKey;
   double                m_dayStartRealizedNetPL;

   int                   DateKey(const datetime dt) const;

public:
                         CPortfolioRiskManager(void);

   void                  Init(const ENUM_CONCURRENCY_MODE mode,
                              const int maxSimultaneousGroups,
                              const int maxSameDirGroups,
                              const int maxOppositeDirGroups,
                              const bool enablePortfolioRiskCap,
                              const double maxPortfolioOpenRiskMoney,
                              const bool enableMaxCandleRisk,
                              const double maxCandleRiskMoney,
                              const bool enableMaxDailyLoss,
                              const double maxDailyLossMoney,
                              const bool enableMaxAccountDD,
                              const double maxAccountDDMoney);

   void                  OnNewTickOrDay(const datetime now, const double currentRealizedNetPL);

   bool                  CanOpenDirectionSlot(const ENUM_SIGNAL_DIRECTION dir,
                                              const CTradeGroupManager &groups,
                                              string &outRejectReason) const;

   bool                  EvaluatePortfolioEntry(const ENUM_SIGNAL_DIRECTION dir,
                                                const double candidateGroupRiskMoney,
                                                const CTradeGroupManager &groups,
                                                const CPaperTradingEngine &engine,
                                                const CRiskManager &riskMgr,
                                                const double currentRealizedNetPL,
                                                const double currentFloatingPL,
                                                const double currentMaxDDMoney,
                                                SPortfolioCheckResult &outResult) const;
  };

//+------------------------------------------------------------------+
CPortfolioRiskManager::CPortfolioRiskManager(void)
   : m_mode(CONCURRENCY_SINGLE_GROUP),
     m_maxSimultaneousGroups(1),
     m_maxSameDirGroups(1),
     m_maxOppositeDirGroups(1),
     m_enablePortfolioRiskCap(false),
     m_maxPortfolioOpenRiskMoney(0.0),
     m_enableMaxCandleRisk(false),
     m_maxCandleRiskMoney(0.0),
     m_enableMaxDailyLoss(false),
     m_maxDailyLossMoney(0.0),
     m_enableMaxAccountDD(false),
     m_maxAccountDDMoney(0.0),
     m_currentDayKey(0),
     m_dayStartRealizedNetPL(0.0)
  {
  }

//+------------------------------------------------------------------+
int CPortfolioRiskManager::DateKey(const datetime dt) const
  {
   MqlDateTime m;
   TimeToStruct(dt, m);
   return m.year * 10000 + m.mon * 100 + m.day;
  }

//+------------------------------------------------------------------+
void CPortfolioRiskManager::Init(const ENUM_CONCURRENCY_MODE mode,
                                 const int maxSimultaneousGroups,
                                 const int maxSameDirGroups,
                                 const int maxOppositeDirGroups,
                                 const bool enablePortfolioRiskCap,
                                 const double maxPortfolioOpenRiskMoney,
                                 const bool enableMaxCandleRisk,
                                 const double maxCandleRiskMoney,
                                 const bool enableMaxDailyLoss,
                                 const double maxDailyLossMoney,
                                 const bool enableMaxAccountDD,
                                 const double maxAccountDDMoney)
  {
   m_mode                      = mode;
   m_maxSimultaneousGroups     = MathMax(1, maxSimultaneousGroups);
   m_maxSameDirGroups          = MathMax(0, maxSameDirGroups);
   m_maxOppositeDirGroups      = MathMax(0, maxOppositeDirGroups);
   m_enablePortfolioRiskCap    = enablePortfolioRiskCap;
   m_maxPortfolioOpenRiskMoney = MathMax(0.0, maxPortfolioOpenRiskMoney);
   m_enableMaxCandleRisk       = enableMaxCandleRisk;
   m_maxCandleRiskMoney        = MathMax(0.0, maxCandleRiskMoney);
   m_enableMaxDailyLoss        = enableMaxDailyLoss;
   m_maxDailyLossMoney         = MathMax(0.0, maxDailyLossMoney);
   m_enableMaxAccountDD        = enableMaxAccountDD;
   m_maxAccountDDMoney         = MathMax(0.0, maxAccountDDMoney);
   m_currentDayKey             = 0;
   m_dayStartRealizedNetPL     = 0.0;
  }

//+------------------------------------------------------------------+
void CPortfolioRiskManager::OnNewTickOrDay(const datetime now, const double currentRealizedNetPL)
  {
   if(now <= 0) return;
   int key = DateKey(now);
   if(m_currentDayKey == 0 || key != m_currentDayKey)
     {
      m_currentDayKey         = key;
      m_dayStartRealizedNetPL = currentRealizedNetPL;
     }
  }

//+------------------------------------------------------------------+
bool CPortfolioRiskManager::CanOpenDirectionSlot(const ENUM_SIGNAL_DIRECTION dir,
                                                 const CTradeGroupManager &groups,
                                                 string &outRejectReason) const
  {
   outRejectReason = "";
   int pending = groups.GetPendingGroupCount();

   if(m_mode == CONCURRENCY_SINGLE_GROUP)
     {
      if(pending >= 1)
        {
         outRejectReason = "Active group open (strict single-group mode)";
         return false;
        }
      return true;
     }

   if(m_mode == CONCURRENCY_DIR_RESTRICTED)
     {
      ENUM_SIGNAL_DIRECTION opp = (dir == SIGNAL_BUY) ? SIGNAL_SELL : SIGNAL_BUY;
      int sameCnt = groups.CountPendingByDirection(dir);
      int oppCnt  = groups.CountPendingByDirection(opp);
      if(sameCnt >= m_maxSameDirGroups)
        {
         outRejectReason = "Same-direction group cap (" + IntegerToString(m_maxSameDirGroups) + ") reached";
         return false;
        }
      if(oppCnt > 0 && pending >= (m_maxSameDirGroups + m_maxOppositeDirGroups))
        {
         outRejectReason = "Combined directional group cap reached";
         return false;
        }
      if(pending >= m_maxSimultaneousGroups)
        {
         outRejectReason = "Max simultaneous groups (" + IntegerToString(m_maxSimultaneousGroups) + ") reached";
         return false;
        }
      return true;
     }

   //--- CONCURRENCY_PORTFOLIO_CAP
   if(pending >= m_maxSimultaneousGroups)
     {
      outRejectReason = "Max simultaneous groups (" + IntegerToString(m_maxSimultaneousGroups) + ") reached";
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
bool CPortfolioRiskManager::EvaluatePortfolioEntry(const ENUM_SIGNAL_DIRECTION dir,
                                                   const double candidateGroupRiskMoney,
                                                   const CTradeGroupManager &groups,
                                                   const CPaperTradingEngine &engine,
                                                   const CRiskManager &riskMgr,
                                                   const double currentRealizedNetPL,
                                                   const double currentFloatingPL,
                                                   const double currentMaxDDMoney,
                                                   SPortfolioCheckResult &outResult) const
  {
   outResult.approved               = false;
   outResult.currentOpenRiskMoney   = engine.GetTotalOpenSLRiskMoney(riskMgr);
   outResult.projectedOpenRiskMoney = outResult.currentOpenRiskMoney + candidateGroupRiskMoney;
   outResult.rejectReason           = "";

   string slotErr = "";
   if(!CanOpenDirectionSlot(dir, groups, slotErr))
     {
      outResult.rejectReason = slotErr;
      return false;
     }

   if(m_enableMaxCandleRisk && m_maxCandleRiskMoney > 0.0)
     {
      if(candidateGroupRiskMoney > m_maxCandleRiskMoney + 1e-8)
        {
         outResult.rejectReason = "Candle structural group risk ($" + DoubleToString(candidateGroupRiskMoney, 2) +
                                  ") exceeds candle risk limit ($" + DoubleToString(m_maxCandleRiskMoney, 2) + ")";
         return false;
        }
     }

   if(m_enablePortfolioRiskCap && m_maxPortfolioOpenRiskMoney > 0.0)
     {
      if(outResult.projectedOpenRiskMoney > m_maxPortfolioOpenRiskMoney + 1e-8)
        {
         outResult.rejectReason = "Projected portfolio open risk ($" + DoubleToString(outResult.projectedOpenRiskMoney, 2) +
                                  ") exceeds portfolio cap ($" + DoubleToString(m_maxPortfolioOpenRiskMoney, 2) + ")";
         return false;
        }
     }

   if(m_enableMaxDailyLoss && m_maxDailyLossMoney > 0.0)
     {
      double dailyPnL = (currentRealizedNetPL + currentFloatingPL) - m_dayStartRealizedNetPL;
      if(dailyPnL <= -m_maxDailyLossMoney)
        {
         outResult.rejectReason = "Daily loss limit reached ($" + DoubleToString(dailyPnL, 2) + ")";
         return false;
        }
     }

   if(m_enableMaxAccountDD && m_maxAccountDDMoney > 0.0)
     {
      if(currentMaxDDMoney >= m_maxAccountDDMoney)
        {
         outResult.rejectReason = "Maximum account drawdown limit reached ($" + DoubleToString(currentMaxDDMoney, 2) + ")";
         return false;
        }
     }

   outResult.approved = true;
   return true;
  }

#endif // __P3_PORTFOLIO_RISK_MANAGER_MQH__
//+------------------------------------------------------------------+
