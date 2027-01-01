//+------------------------------------------------------------------+
//|                                             IExecutionEngine.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Abstract interface shared by Paper & Broker execution engines  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_IEXECUTION_ENGINE_MQH__
#define __P4_IEXECUTION_ENGINE_MQH__

#include "ExecutionTypes.mqh"
#include "..\Risk\RiskManager.mqh"

//+------------------------------------------------------------------+
class IExecutionEngine
  {
public:
   virtual           ~IExecutionEngine(void) {}

   virtual ENUM_EXECUTION_MODE GetMode(void) const { return EXEC_PAPER_TRADING; }
   virtual bool      IsBrokerExecution(void) const { return false; }

   virtual long      GetNextTradeId(void) const { return 1; }
   virtual void      SetNextTradeId(const long nextId) {}
   virtual void      SetSignalTimestampUs(const ulong tsUs) {}

   virtual int       GetOpenTradeCount(void) const { return 0; }
   virtual bool      GetOpenTrade(const int index, SManagedTrade &outTrade) const { return false; }
   virtual bool      FindOpenTradeByPositionId(const ulong posId, SManagedTrade &outTrade) const { return false; }

   virtual double    GetTotalFloatingPL(void) const { return 0.0; }
   virtual double    GetTotalOpenSLRiskMoney(const CRiskManager &riskMgr) const { return 0.0; }

   virtual void      ClearOpenTrades(void) {}
   virtual bool      RestoreOpenTrade(const SManagedTrade &trade) { return false; }
   virtual bool      RemoveOpenTradeByIndex(const int index, SManagedTrade &outRemoved) { return false; }
   virtual bool      UpdateOpenTradeByPositionId(const SManagedTrade &updated) { return false; }

   virtual bool      OpenGroup(const long groupId,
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
      outError = "Not implemented";
      return false;
     }

   virtual bool      CloseTradeByIndex(const int index,
                                       const string closeReason,
                                       const CRiskManager &riskMgr,
                                       SManagedTrade &outClosedTrade,
                                       string &outError)
     {
      outError = "Not implemented";
      return false;
     }

   virtual bool      CloseGroup(const long groupId,
                                const string closeReason,
                                const CRiskManager &riskMgr,
                                SManagedTrade &outClosedTrades[],
                                string &outError)
     {
      outError = "Not implemented";
      return false;
     }

   virtual bool      CloseAllOpenTrades(const string closeReason,
                                        const CRiskManager &riskMgr,
                                        SManagedTrade &outClosedTrades[],
                                        string &outError)
     {
      outError = "Not implemented";
      return false;
     }

   virtual void      ProcessTick(const MqlTick &tick,
                                 const CRiskManager &riskMgr,
                                 SManagedTrade &outClosedTrades[])
     {
      ArrayResize(outClosedTrades, 0);
     }
  };

#endif // __P4_IEXECUTION_ENGINE_MQH__
//+------------------------------------------------------------------+
