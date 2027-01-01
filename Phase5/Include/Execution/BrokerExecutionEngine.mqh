//+------------------------------------------------------------------+
//|                                        BrokerExecutionEngine.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   MT5 Hedge-account CTrade execution, margin/stop preflight,     |
//|   bounded retry on non-executed requotes & position sync         |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_BROKER_EXECUTION_ENGINE_MQH__
#define __P4_BROKER_EXECUTION_ENGINE_MQH__

#include <Trade/Trade.mqh>
#include "IExecutionEngine.mqh"
#include "..\Risk\AccountSafetyGuard.mqh"
#include "..\Risk\StopLevelValidator.mqh"
#include "..\Risk\MarginManager.mqh"

//+------------------------------------------------------------------+
class CBrokerExecutionEngine : public IExecutionEngine
  {
private:
   CTrade         m_trade;
   string         m_symbol;
   long           m_magicNumber;
   bool           m_allowRealAccountExecution;
   bool           m_requireDemoOnly;
   ulong          m_deviationPoints;
   int            m_maxRetryAttempts;
   int            m_retryDelayMs;
   double         m_minFreeMarginReserveMoney;
   double         m_minFreeMarginReservePct;
   long           m_nextTradeId;
   ulong          m_lastSignalUs;
   SManagedTrade  m_openTrades[];

   ENUM_ORDER_TYPE_FILLING ResolveFillingMode(void) const;
   bool           IsSafeRetryableRetcode(const uint retcode) const;
   bool           IsUncertainRetcode(const uint retcode) const;
   bool           IsPositionIdTracked(const ulong posId) const;
   ulong          FindPositionIdForOrderOrComment(const ulong dealTicket,
                                                  const ulong orderTicket,
                                                  const string comment) const;
   bool           FetchClosingDealStats(const ulong posId,
                                        datetime &outCloseTime,
                                        double &outClosePrice,
                                        double &outGrossPL,
                                        double &outCommission,
                                        double &outSwap,
                                        string &outReason,
                                        ulong &outCloseDealId) const;
   void           FetchPartialOutStats(const ulong posId,
                                       double &outPartialVol,
                                       double &outPartialGrossPL) const;

public:
                  CBrokerExecutionEngine(void);
                 ~CBrokerExecutionEngine(void) {}

   void           Init(const string symbol,
                       const long magicNumber,
                       const bool allowRealAccountExecution,
                       const ulong deviationPoints = 30,
                       const int maxRetryAttempts = 2,
                       const int retryDelayMs = 100,
                       const double minFreeMarginReserveMoney = 50.0,
                       const double minFreeMarginReservePct = 10.0,
                       const long nextTradeId = 1,
                       const bool requireDemoOnly = true);

   virtual ENUM_EXECUTION_MODE GetMode(void) const { return EXEC_BROKER_ORDERS; }
   virtual bool   IsBrokerExecution(void) const { return true; }
   bool           GetAllowRealAccountExecution(void) const { return m_allowRealAccountExecution; }
   bool           GetRequireDemoOnly(void) const { return m_requireDemoOnly; }
   virtual void   SetSignalTimestampUs(const ulong tsUs) { m_lastSignalUs = tsUs; }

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
CBrokerExecutionEngine::CBrokerExecutionEngine(void)
   : m_symbol(""),
     m_magicNumber(0),
     m_allowRealAccountExecution(false),
     m_requireDemoOnly(true),
     m_deviationPoints(30),
     m_maxRetryAttempts(2),
     m_retryDelayMs(100),
     m_minFreeMarginReserveMoney(50.0),
     m_minFreeMarginReservePct(10.0),
     m_nextTradeId(1),
     m_lastSignalUs(0)
  {
   ArrayResize(m_openTrades, 0);
  }

//+------------------------------------------------------------------+
void CBrokerExecutionEngine::Init(const string symbol,
                                  const long magicNumber,
                                  const bool allowRealAccountExecution,
                                  const ulong deviationPoints,
                                  const int maxRetryAttempts,
                                  const int retryDelayMs,
                                  const double minFreeMarginReserveMoney,
                                  const double minFreeMarginReservePct,
                                  const long nextTradeId,
                                  const bool requireDemoOnly)
  {
   m_symbol                    = symbol;
   m_magicNumber               = magicNumber;
   m_allowRealAccountExecution = allowRealAccountExecution;
   m_requireDemoOnly           = requireDemoOnly;
   m_deviationPoints           = deviationPoints;
   m_maxRetryAttempts          = MathMax(0, MathMin(5, maxRetryAttempts));
   m_retryDelayMs              = MathMax(0, MathMin(1000, retryDelayMs));
   m_minFreeMarginReserveMoney = MathMax(0.0, minFreeMarginReserveMoney);
   m_minFreeMarginReservePct   = MathMax(0.0, minFreeMarginReservePct);
   m_nextTradeId               = MathMax(1, nextTradeId);
   m_lastSignalUs              = 0;

   m_trade.SetExpertMagicNumber((ulong)m_magicNumber);
   m_trade.SetDeviationInPoints(m_deviationPoints);
   m_trade.SetTypeFilling(ResolveFillingMode());
   m_trade.SetAsyncMode(false);
  }

//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING CBrokerExecutionEngine::ResolveFillingMode(void) const
  {
   long filling = SymbolInfoInteger(m_symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) != 0)
      return ORDER_FILLING_FOK;
   if((filling & SYMBOL_FILLING_IOC) != 0)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
  }

//+------------------------------------------------------------------+
//| Retry ONLY when broker guarantees the prior attempt did NOT fill |
//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::IsSafeRetryableRetcode(const uint retcode) const
  {
   return (retcode == TRADE_RETCODE_REQUOTE ||
           retcode == TRADE_RETCODE_PRICE_CHANGED ||
           retcode == TRADE_RETCODE_PRICE_OFF);
  }

//+------------------------------------------------------------------+
//| Never blindly retry uncertain states (prevents duplicate trades) |
//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::IsUncertainRetcode(const uint retcode) const
  {
   return (retcode == TRADE_RETCODE_TIMEOUT ||
           retcode == TRADE_RETCODE_CONNECTION);
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::IsPositionIdTracked(const ulong posId) const
  {
   if(posId == 0) return false;
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      if(m_openTrades[i].brokerPositionId == posId)
         return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
ulong CBrokerExecutionEngine::FindPositionIdForOrderOrComment(const ulong dealTicket,
                                                              const ulong orderTicket,
                                                              const string comment) const
  {
   if(dealTicket > 0 && HistorySelect(TimeCurrent() - 600, TimeCurrent() + 60))
     {
      long pid = HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
      if(pid > 0)
         return (ulong)pid;
     }

   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != m_magicNumber) continue;

      ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(posId == 0) posId = ticket;

      if(IsPositionIdTracked(posId))
         continue;

      if(comment != "" && PositionGetString(POSITION_COMMENT) == comment)
         return posId;

      if(orderTicket > 0 && ticket == orderTicket)
         return posId;
     }

   return 0;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::FetchClosingDealStats(const ulong posId,
                                                   datetime &outCloseTime,
                                                   double &outClosePrice,
                                                   double &outGrossPL,
                                                   double &outCommission,
                                                   double &outSwap,
                                                   string &outReason,
                                                   ulong &outCloseDealId) const
  {
   outCloseTime  = TimeCurrent();
   outClosePrice = 0.0;
   outGrossPL    = 0.0;
   outCommission = 0.0;
   outSwap       = 0.0;
   outReason     = "MANUAL";
   outCloseDealId = 0;

   if(posId == 0 || !HistorySelectByPosition(posId))
      return false;

   double totalComm = 0.0;
   double totalSwap = 0.0;
   double totalProf = 0.0;
   bool   foundOut  = false;

   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
     {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;

      totalComm += HistoryDealGetDouble(dTicket, DEAL_COMMISSION);
      totalSwap += HistoryDealGetDouble(dTicket, DEAL_SWAP);
      totalProf += HistoryDealGetDouble(dTicket, DEAL_PROFIT);

      long entryType = HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_OUT_BY || entryType == DEAL_ENTRY_INOUT)
        {
         foundOut      = true;
         outCloseTime  = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);
         outClosePrice = HistoryDealGetDouble(dTicket, DEAL_PRICE);
         outCloseDealId = dTicket;

         long reason = HistoryDealGetInteger(dTicket, DEAL_REASON);
         if(reason == DEAL_REASON_SL)
            outReason = "SL";
         else if(reason == DEAL_REASON_TP)
            outReason = "TP";
         else if(reason == DEAL_REASON_SO)
            outReason = "STOP_OUT";
         else
            outReason = "MANUAL";
        }
     }

   //--- Keep stored commission positive cost convention (net = gross - comm + swap)
   outCommission = -totalComm;
   outSwap       = totalSwap;
   outGrossPL    = totalProf;
   return foundOut;
  }

//+------------------------------------------------------------------+
void CBrokerExecutionEngine::FetchPartialOutStats(const ulong posId,
                                                  double &outPartialVol,
                                                  double &outPartialGrossPL) const
  {
   outPartialVol     = 0.0;
   outPartialGrossPL = 0.0;
   if(posId == 0 || !HistorySelectByPosition(posId))
      return;

   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
     {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;
      long entryType = HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_OUT_BY || entryType == DEAL_ENTRY_INOUT)
        {
         outPartialVol     += HistoryDealGetDouble(dTicket, DEAL_VOLUME);
         outPartialGrossPL += HistoryDealGetDouble(dTicket, DEAL_PROFIT);
        }
     }
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::GetOpenTrade(const int index, SManagedTrade &outTrade) const
  {
   if(index < 0 || index >= ArraySize(m_openTrades))
      return false;
   outTrade = m_openTrades[index];
   return true;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::FindOpenTradeByPositionId(const ulong posId, SManagedTrade &outTrade) const
  {
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      if(m_openTrades[i].brokerPositionId == posId)
        {
         outTrade = m_openTrades[i];
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
double CBrokerExecutionEngine::GetTotalFloatingPL(void) const
  {
   double total = 0.0;
   for(int i = 0; i < ArraySize(m_openTrades); i++)
      total += m_openTrades[i].floatingPL;
   return total;
  }

//+------------------------------------------------------------------+
double CBrokerExecutionEngine::GetTotalOpenSLRiskMoney(const CRiskManager &riskMgr) const
  {
   double totalRisk = 0.0;
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      double sl = m_openTrades[i].stopLoss;
      double lp = m_openTrades[i].entryPrice;
      double vol = m_openTrades[i].lotSize;
      if(m_openTrades[i].brokerPositionId > 0 && PositionSelectByTicket(m_openTrades[i].brokerPositionId))
        {
         double liveSL = PositionGetDouble(POSITION_SL);
         if(liveSL > 0.0) sl = liveSL;
         double liveVol = PositionGetDouble(POSITION_VOLUME);
         if(liveVol > 0.0) vol = liveVol;
        }
      double trRisk = 0.0;
      if(sl > 0.0 && riskMgr.CalculatePlannedTradeRisk(m_openTrades[i].direction, vol, lp, sl, trRisk))
         totalRisk += trRisk;
     }
   return totalRisk;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::RestoreOpenTrade(const SManagedTrade &trade)
  {
   if(!trade.isOpen || trade.groupId <= 0 || trade.lotSize <= 0.0)
      return false;

   if(trade.brokerPositionId > 0 && IsPositionIdTracked(trade.brokerPositionId))
      return true;

   int n = ArraySize(m_openTrades);
   ArrayResize(m_openTrades, n + 1);
   m_openTrades[n] = trade;

   if(trade.tradeId >= m_nextTradeId)
      m_nextTradeId = trade.tradeId + 1;
   return true;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::RemoveOpenTradeByIndex(const int index, SManagedTrade &outRemoved)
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
bool CBrokerExecutionEngine::UpdateOpenTradeByPositionId(const SManagedTrade &updated)
  {
   for(int i = 0; i < ArraySize(m_openTrades); i++)
     {
      if(m_openTrades[i].brokerPositionId == updated.brokerPositionId && updated.brokerPositionId > 0)
        {
         m_openTrades[i] = updated;
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::OpenGroup(const long groupId,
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

   //--- 1. Double-check real-account lock, Demo-only lock, hedge account & permissions BEFORE ANY ORDER
   SAccountSafetyResult safety;
   if(!CAccountSafetyGuard::ValidateLiveEnvironment(m_symbol,
                                                    EXEC_BROKER_ORDERS,
                                                    m_allowRealAccountExecution,
                                                    safety,
                                                    m_requireDemoOnly))
     {
      outError = "[SafetyLock] " + safety.rejectReason;
      outResult.errorMessage = outError;
      return false;
     }

   if(groupId <= 0 || (direction != SIGNAL_BUY && direction != SIGNAL_SELL) ||
      tradeCount <= 0 || tradeCount > P4_MAX_GROUP_TRADES || stopLoss <= 0.0)
     {
      outError = "Invalid group parameters in BrokerExecutionEngine::OpenGroup";
      outResult.errorMessage = outError;
      return false;
     }

   if(ArraySize(lots) != tradeCount || ArraySize(entryPrices) != tradeCount || ArraySize(takeProfits) != tradeCount)
     {
      outError = "Mismatched array sizes in BrokerExecutionEngine::OpenGroup";
      outResult.errorMessage = outError;
      return false;
     }

   outResult.requestedCount = tradeCount;

   //--- 2. Preflight batch STOPS_LEVEL / FREEZE_LEVEL / Tick size against live quotes
   for(int i = 0; i < tradeCount; i++)
     {
      bool requireTP = (takeProfits[i] > 0.0);
      SStopValidationResult stopCheck;
      if(!CStopLevelValidator::ValidateLive(m_symbol, direction, stopLoss, takeProfits[i], requireTP, stopCheck))
        {
         outError = "[StopValidation] Trade #" + IntegerToString(i + 1) + ": " + stopCheck.rejectReason;
         outResult.errorMessage = outError;
         return false;
        }
     }

   //--- 3. Preflight aggregate OrderCalcMargin() & safety reserve for ENTIRE batch
   CMarginManager marginMgr;
   marginMgr.Init(m_symbol, m_minFreeMarginReserveMoney, m_minFreeMarginReservePct);
   SMarginCheckResult marginCheck;
   if(!marginMgr.CheckBatchMargin(direction, lots, tradeCount, entryPrices[0], marginCheck))
     {
      outError = "[MarginCheck] " + marginCheck.rejectReason;
      outResult.errorMessage = outError;
      return false;
     }

   //--- 4. Refresh filling mode & place synchronous orders with bounded safe retries
   m_trade.SetExpertMagicNumber((ulong)m_magicNumber);
   m_trade.SetDeviationInPoints(m_deviationPoints);
   m_trade.SetTypeFilling(ResolveFillingMode());
   m_trade.SetAsyncMode(false);

   ArrayResize(outCreatedTradeIds, tradeCount);
   for(int i = 0; i < tradeCount; i++)
      outCreatedTradeIds[i] = 0;

   ENUM_ORDER_TYPE orderType = (direction == SIGNAL_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   for(int i = 0; i < tradeCount; i++)
     {
      string comment = (ArraySize(comments) == tradeCount && comments[i] != "")
                       ? comments[i]
                       : ("G" + IntegerToString(groupId) + "_T" + IntegerToString(i + 1));

      bool filled = false;
      uint lastRet = 0;
      string lastDesc = "";
      double pt = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      if(pt <= 0.0) pt = 0.01;

      for(int attempt = 0; attempt <= m_maxRetryAttempts; attempt++)
        {
         MqlTick liveTick;
         if(!SymbolInfoTick(m_symbol, liveTick) || liveTick.bid <= 0.0 || liveTick.ask <= 0.0)
           {
            lastDesc = "Missing live quote";
            break;
           }

         double quotePrice = (direction == SIGNAL_BUY) ? liveTick.ask : liveTick.bid;
         double normPrice  = P4NormalizePriceToTick(m_symbol, quotePrice);
         double liveSpread = MathMax(0.0, (liveTick.ask - liveTick.bid) / pt);

         outResult.fills[i].requestedLot    = lots[i];
         outResult.fills[i].requestedPrice  = normPrice;
         outResult.fills[i].spreadPoints    = liveSpread;

         SStopValidationResult recheck;
         bool requireTP = (takeProfits[i] > 0.0);
         if(!CStopLevelValidator::ValidateLive(m_symbol, direction, stopLoss, takeProfits[i], requireTP, recheck))
           {
            lastDesc = "Re-check stop invalid before send: " + recheck.rejectReason;
            break;
           }

         ulong tSubmitUs = GetMicrosecondCount();
         bool sent = m_trade.PositionOpen(m_symbol,
                                          orderType,
                                          lots[i],
                                          normPrice,
                                          recheck.normalizedSL,
                                          recheck.normalizedTP,
                                          comment);
         ulong tRespUs   = GetMicrosecondCount();
         lastRet  = m_trade.ResultRetcode();
         lastDesc = m_trade.ResultRetcodeDescription();

         double subToRespMs = (tRespUs >= tSubmitUs) ? ((double)(tRespUs - tSubmitUs) / 1000.0) : 0.0;
         double sigToSubMs  = (m_lastSignalUs > 0 && tSubmitUs >= m_lastSignalUs && (tSubmitUs - m_lastSignalUs) < 60000000)
                              ? ((double)(tSubmitUs - m_lastSignalUs) / 1000.0)
                              : 0.0;
         double totalLatMs  = sigToSubMs + subToRespMs;

         outResult.fills[i].signalToSubmitMs   = sigToSubMs;
         outResult.fills[i].submitToResponseMs = subToRespMs;
         outResult.fills[i].totalLatencyMs     = totalLatMs;

         if(sent && (lastRet == TRADE_RETCODE_DONE || lastRet == TRADE_RETCODE_DONE_PARTIAL ||
                     lastRet == TRADE_RETCODE_PLACED))
           {
            double execVol = m_trade.ResultVolume();
            if(execVol <= 0.0) execVol = lots[i];

            ulong ordTicket = m_trade.ResultOrder();
            ulong dlTicket  = m_trade.ResultDeal();
            double execPx   = m_trade.ResultPrice();
            if(execPx <= 0.0) execPx = normPrice;

            double slipPriceUnits = execPx - normPrice; // Actual fill minus expected executable price
            double signedSlipPts  = ((direction == SIGNAL_BUY) ? (normPrice - execPx) : (execPx - normPrice)) / pt; // +=favorable, -=adverse
            double absSlipPts     = MathAbs(slipPriceUnits) / pt;

            ulong posId = FindPositionIdForOrderOrComment(dlTicket, ordTicket, comment);

            long assignedId = m_nextTradeId++;
            outCreatedTradeIds[i] = assignedId;

            SManagedTrade tr;
            ResetManagedTrade(tr);
            tr.tradeId              = assignedId;
            tr.groupId              = groupId;
            tr.tradeIndexInGroup    = i;
            tr.magicNumber          = m_magicNumber;
            tr.isBrokerOrder        = true;
            tr.brokerOrderTicket    = ordTicket;
            tr.brokerPositionId     = posId;
            tr.orderComment         = comment;
            tr.direction            = direction;
            tr.lotSize              = execVol;
            tr.entryPrice           = execPx;
            tr.stopLoss             = recheck.normalizedSL;
            tr.takeProfit           = recheck.normalizedTP;
            tr.openTime             = (liveTick.time > 0) ? liveTick.time : openTime;
            tr.lastSwapDayIndex     = (int)(tr.openTime / 86400);
            tr.entrySpreadPoints    = liveSpread;
            tr.commission           = 0.0;
            tr.swap                 = 0.0;
            tr.isOpen               = true;
            tr.requestedPrice       = normPrice;
            tr.signedSlippagePoints = signedSlipPts;
            tr.absSlippagePoints    = absSlipPts;
            tr.slippagePriceUnits   = slipPriceUnits;
            tr.signalToSubmitMs     = sigToSubMs;
            tr.submitToResponseMs   = subToRespMs;
            tr.totalLatencyMs       = totalLatMs;
            tr.execRetcode          = lastRet;

            int curN = ArraySize(m_openTrades);
            ArrayResize(m_openTrades, curN + 1);
            m_openTrades[curN] = tr;

            outResult.fills[i].success              = true;
            outResult.fills[i].isPartialFill        = (lastRet == TRADE_RETCODE_DONE_PARTIAL || MathAbs(execVol - lots[i]) > 1e-6);
            outResult.fills[i].tradeId              = assignedId;
            outResult.fills[i].groupId              = groupId;
            outResult.fills[i].tradeIndexInGroup    = i;
            outResult.fills[i].orderTicket          = ordTicket;
            outResult.fills[i].positionId           = posId;
            outResult.fills[i].dealTicket           = dlTicket;
            outResult.fills[i].requestedLot         = lots[i];
            outResult.fills[i].filledLot            = execVol;
            outResult.fills[i].fillPrice            = execPx;
            outResult.fills[i].stopLoss             = recheck.normalizedSL;
            outResult.fills[i].takeProfit           = recheck.normalizedTP;
            outResult.fills[i].openTime             = tr.openTime;
            outResult.fills[i].spreadPoints         = liveSpread;
            outResult.fills[i].retcode              = lastRet;
            outResult.fills[i].retcodeDesc          = lastDesc;
            outResult.fills[i].requestedPrice       = normPrice;
            outResult.fills[i].signedSlippagePoints = signedSlipPts;
            outResult.fills[i].absSlippagePoints    = absSlipPts;
            outResult.fills[i].slippagePriceUnits   = slipPriceUnits;

            if(outResult.fills[i].isPartialFill)
               outResult.partialExecution = true;

            outResult.filledCount++;
            filled = true;
            break;
           }

         outResult.fills[i].retcode     = lastRet;
         outResult.fills[i].retcodeDesc = lastDesc;

         if(IsUncertainRetcode(lastRet))
           {
            outResult.fills[i].uncertainResponse = true;
            outResult.uncertainState             = true;
            outError = "Uncertain broker response retcode=" + IntegerToString(lastRet) +
                       " (" + lastDesc + "); halting further orders to avoid duplicates";
            outResult.fills[i].errorMessage = outError;
            break;
           }

         if(!IsSafeRetryableRetcode(lastRet) || attempt == m_maxRetryAttempts)
            break;

         if(m_retryDelayMs > 0)
            Sleep(m_retryDelayMs);
        }

      if(!filled)
        {
         if(outError == "")
            outError = "Order failed for trade #" + IntegerToString(i + 1) +
                       " retcode=" + IntegerToString(lastRet) + " (" + lastDesc + ")";
         outResult.fills[i].errorMessage = outError;
         if(outResult.filledCount > 0)
            outResult.partialExecution = true;
         outResult.errorMessage = outError;
         m_lastSignalUs = 0;
         return false;
        }
     }

   m_lastSignalUs = 0;
   outResult.allSucceeded = (outResult.filledCount == tradeCount);
   return outResult.allSucceeded;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::CloseTradeByIndex(const int index,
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
      outError = "Invalid trade index in BrokerExecutionEngine::CloseTradeByIndex";
      return false;
     }

   SManagedTrade tr = m_openTrades[index];
   ulong posId = tr.brokerPositionId;
   if(posId == 0)
     {
      outError = "Cannot close broker trade without valid brokerPositionId";
      return false;
     }

   //--- If already closed externally before close command, reconcile cleanly
   if(!PositionSelectByTicket(posId))
     {
      datetime cTime = 0; double cPx = 0.0, gross = 0.0, comm = 0.0, swp = 0.0; string rsn = ""; ulong dId = 0;
      FetchClosingDealStats(posId, cTime, cPx, gross, comm, swp, rsn, dId);
      tr.isOpen            = false;
      tr.closeTime         = cTime;
      tr.closePrice        = cPx;
      tr.closeReason       = (rsn != "") ? rsn : closeReason;
      tr.grossPL           = gross;
      tr.commission        = comm;
      tr.swap              = swp;
      tr.netPL             = gross - comm + swp;
      tr.brokerCloseDealId = dId;
      tr.floatingPL        = 0.0;
      outClosedTrade       = tr;
      for(int i = index; i < n - 1; i++) m_openTrades[i] = m_openTrades[i + 1];
      ArrayResize(m_openTrades, n - 1);
      return true;
     }

   //--- Verify ownership by symbol & magic
   if(PositionGetString(POSITION_SYMBOL) != m_symbol ||
      PositionGetInteger(POSITION_MAGIC) != m_magicNumber)
     {
      outError = "Refusing to close position not owned by this EA/Magic";
      return false;
     }

   m_trade.SetExpertMagicNumber((ulong)m_magicNumber);
   m_trade.SetDeviationInPoints(m_deviationPoints);
   m_trade.SetTypeFilling(ResolveFillingMode());

   if(!m_trade.PositionClose(posId, m_deviationPoints))
     {
      outError = "PositionClose failed retcode=" + IntegerToString(m_trade.ResultRetcode()) +
                 " (" + m_trade.ResultRetcodeDescription() + ")";
      return false;
     }

   uint ret = m_trade.ResultRetcode();
   if(ret != TRADE_RETCODE_DONE && ret != TRADE_RETCODE_DONE_PARTIAL)
     {
      outError = "PositionClose unexpected retcode=" + IntegerToString(ret) +
                 " (" + m_trade.ResultRetcodeDescription() + ")";
      return false;
     }

   datetime cTime = 0; double cPx = 0.0, gross = 0.0, comm = 0.0, swp = 0.0; string rsn = ""; ulong dId = 0;
   FetchClosingDealStats(posId, cTime, cPx, gross, comm, swp, rsn, dId);
   if(cPx <= 0.0) cPx = m_trade.ResultPrice();

   tr.isOpen            = false;
   tr.closeTime         = (cTime > 0) ? cTime : TimeCurrent();
   tr.closePrice        = cPx;
   tr.closeReason       = (closeReason != "") ? closeReason : rsn;
   tr.grossPL           = gross;
   tr.commission        = comm;
   tr.swap              = swp;
   tr.netPL             = gross - comm + swp;
   tr.brokerCloseDealId = dId;
   tr.floatingPL        = 0.0;

   outClosedTrade = tr;

   for(int i = index; i < n - 1; i++)
      m_openTrades[i] = m_openTrades[i + 1];
   ArrayResize(m_openTrades, n - 1);
   return true;
  }

//+------------------------------------------------------------------+
bool CBrokerExecutionEngine::CloseGroup(const long groupId,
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
bool CBrokerExecutionEngine::CloseAllOpenTrades(const string closeReason,
                                                const CRiskManager &riskMgr,
                                                SManagedTrade &outClosedTrades[],
                                                string &outError)
  {
   outError = "";
   ArrayResize(outClosedTrades, 0);

   bool allOk = true;
   for(int i = ArraySize(m_openTrades) - 1; i >= 0; i--)
     {
      SManagedTrade closed;
      string err = "";
      if(!CloseTradeByIndex(i, closeReason, riskMgr, closed, err))
        {
         allOk = false;
         if(outError == "") outError = err;
         continue;
        }
      int c = ArraySize(outClosedTrades);
      ArrayResize(outClosedTrades, c + 1);
      outClosedTrades[c] = closed;
     }
   return allOk;
  }

//+------------------------------------------------------------------+
//| Sync floating P/L and detect SL/TP/Manual broker closes cleanly  |
//+------------------------------------------------------------------+
void CBrokerExecutionEngine::ProcessTick(const MqlTick &tick,
                                         const CRiskManager &riskMgr,
                                         SManagedTrade &outClosedTrades[])
  {
   ArrayResize(outClosedTrades, 0);
   int count = ArraySize(m_openTrades);
   if(count == 0)
      return;

   SManagedTrade remaining[];
   ArrayResize(remaining, 0);

   for(int i = 0; i < count; i++)
     {
      SManagedTrade tr = m_openTrades[i];
      if(!tr.isOpen)
         continue;

      if(tr.brokerPositionId > 0 && PositionSelectByTicket(tr.brokerPositionId))
        {
         double pt         = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
         if(pt <= 0.0) pt  = 0.01;
         double liveProfit = PositionGetDouble(POSITION_PROFIT);
         double liveSwap   = PositionGetDouble(POSITION_SWAP);
         double liveVol    = PositionGetDouble(POSITION_VOLUME);
         double liveSL     = PositionGetDouble(POSITION_SL);
         double liveTP     = PositionGetDouble(POSITION_TP);

         //--- R5: Detect partial close volume reductions & reconcile intermediate deals
         if(liveVol < tr.lotSize - 1e-6)
           {
            double partVol = 0.0, partGross = 0.0;
            FetchPartialOutStats(tr.brokerPositionId, partVol, partGross);
            tr.partialClosedVolume = MathMax(tr.partialClosedVolume, partVol);
            tr.partialRealizedPL   = partGross;
            tr.lotSize             = liveVol;
           }
         else
            tr.lotSize = liveVol;

         //--- R8: Detect external manual SL/TP modification without overwriting it
         if((liveSL > 0.0 && MathAbs(liveSL - tr.stopLoss) > pt * 0.5) ||
            (liveTP > 0.0 && MathAbs(liveTP - tr.takeProfit) > pt * 0.5))
           {
            tr.stopLoss   = liveSL;
            tr.takeProfit = liveTP;
            tr.externalStopModifiedCount++;
           }

         tr.swap           = liveSwap;
         tr.floatingPL     = liveProfit + liveSwap - tr.commission;

         int r = ArraySize(remaining);
         ArrayResize(remaining, r + 1);
         remaining[r] = tr;
        }
      else
        {
         //--- Position closed via SL/TP/manual on broker side
         datetime cTime = 0; double cPx = 0.0, gross = 0.0, comm = 0.0, swp = 0.0; string rsn = ""; ulong dId = 0;
         FetchClosingDealStats(tr.brokerPositionId, cTime, cPx, gross, comm, swp, rsn, dId);

         tr.isOpen            = false;
         tr.closeTime         = cTime;
         tr.closePrice        = cPx;
         tr.closeReason       = rsn;
         tr.grossPL           = gross;
         tr.commission        = comm;
         tr.swap              = swp;
         tr.netPL             = gross - comm + swp;
         tr.brokerCloseDealId = dId;
         tr.floatingPL        = 0.0;

         int c = ArraySize(outClosedTrades);
         ArrayResize(outClosedTrades, c + 1);
         outClosedTrades[c] = tr;
        }
     }

   int remCount = ArraySize(remaining);
   ArrayResize(m_openTrades, remCount);
   for(int i = 0; i < remCount; i++)
      m_openTrades[i] = remaining[i];
  }

#endif // __P4_BROKER_EXECUTION_ENGINE_MQH__
//+------------------------------------------------------------------+
