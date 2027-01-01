//+------------------------------------------------------------------+
//|                                               ExecutionTypes.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Shared leaf enums and structures for Paper & Broker execution  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_EXECUTION_TYPES_MQH__
#define __P4_EXECUTION_TYPES_MQH__

#define P4_MAX_GROUP_TRADES 16

//+------------------------------------------------------------------+
enum ENUM_SIGNAL_DIRECTION
  {
   SIGNAL_NONE = 0,
   SIGNAL_BUY  = 1,
   SIGNAL_SELL = -1
  };

//+------------------------------------------------------------------+
enum ENUM_EXECUTION_MODE
  {
   EXEC_PAPER_TRADING = 0, // Internal simulation only (NO real broker orders)
   EXEC_BROKER_ORDERS = 1  // MT5 Hedge CTrade execution (requires explicit safety checks)
  };

//+------------------------------------------------------------------+
enum ENUM_CLOSE_REASON
  {
   CLOSE_NONE         = 0,
   CLOSE_SL           = 1,
   CLOSE_TP           = 2,
   CLOSE_MANUAL       = 3,
   CLOSE_BASKET_TP    = 4,
   CLOSE_BASKET_SL    = 5,
   CLOSE_TIMEOUT      = 6,
   CLOSE_EMERGENCY    = 7,
   CLOSE_RECONCILED   = 8
  };

//+------------------------------------------------------------------+
string SignalDirectionToString(const ENUM_SIGNAL_DIRECTION dir)
  {
   if(dir == SIGNAL_BUY)  return "BUY";
   if(dir == SIGNAL_SELL) return "SELL";
   return "NONE";
  }

//+------------------------------------------------------------------+
string ExecutionModeToString(const ENUM_EXECUTION_MODE mode)
  {
   if(mode == EXEC_BROKER_ORDERS) return "BROKER_ORDERS";
   return "PAPER_TRADING";
  }

//+------------------------------------------------------------------+
string CloseReasonToString(const ENUM_CLOSE_REASON reason)
  {
   switch(reason)
     {
      case CLOSE_SL:         return "SL";
      case CLOSE_TP:         return "TP";
      case CLOSE_MANUAL:     return "MANUAL";
      case CLOSE_BASKET_TP:  return "BASKET_TP";
      case CLOSE_BASKET_SL:  return "BASKET_SL";
      case CLOSE_TIMEOUT:    return "TIMEOUT";
      case CLOSE_EMERGENCY:  return "EMERGENCY";
      case CLOSE_RECONCILED: return "RECONCILED";
     }
   return "UNKNOWN";
  }

//+------------------------------------------------------------------+
struct SManagedTrade
  {
   long                  tradeId;             // Internal/logical trade ID
   long                  groupId;             // Opportunity or basket ID
   int                   tradeIndexInGroup;   // 0..N-1
   long                  magicNumber;         // Owning EA MagicNumber
   bool                  isBrokerOrder;       // false=Paper sim, true=MT5 broker position
   ulong                 brokerOrderTicket;   // Entry order ticket (if broker)
   ulong                 brokerPositionId;    // POSITION_IDENTIFIER (if broker)
   ulong                 brokerCloseDealId;   // Closing deal ticket (if broker)
   string                orderComment;        // Structured comment e.g. G123_T1
   ENUM_SIGNAL_DIRECTION direction;
   double                lotSize;
   double                entryPrice;
   double                stopLoss;
   double                takeProfit;
   datetime              openTime;
   int                   lastSwapDayIndex;    // floor(time / 86400) for Paper swap accrual
   double                entrySpreadPoints;
   double                commission;
   double                swap;
   bool                  isOpen;
   datetime              closeTime;
   double                closePrice;
   string                closeReason;
   double                grossPL;
   double                netPL;
   double                floatingPL;
   //--- Phase 5 Execution Quality, Partial Close (R5) & External SL/TP (R8)
   double                requestedPrice;
   double                signedSlippagePoints;
   double                absSlippagePoints;
   double                slippagePriceUnits;
   double                signalToSubmitMs;
   double                submitToResponseMs;
   double                totalLatencyMs;
   uint                  execRetcode;
   double                partialClosedVolume;
   double                partialRealizedPL;
   int                   externalStopModifiedCount;
  };

//+------------------------------------------------------------------+
struct SExecutionTradeRequest
  {
   string                symbol;
   long                  magicNumber;
   long                  groupId;
   int                   tradeIndexInGroup;
   ENUM_SIGNAL_DIRECTION direction;
   double                lotSize;
   double                entryPriceHint;
   double                stopLoss;
   double                takeProfit;
   ulong                 deviationPoints;
   double                slippagePointsPerSide;
   string                comment;
  };

//+------------------------------------------------------------------+
struct SExecutionTradeFill
  {
   bool                  success;
   bool                  uncertainResponse;   // True if timeout/connection left state uncertain
   bool                  isPartialFill;
   long                  tradeId;
   long                  groupId;
   int                   tradeIndexInGroup;
   ulong                 orderTicket;
   ulong                 positionId;
   ulong                 dealTicket;
   double                requestedLot;
   double                filledLot;
   double                fillPrice;
   double                stopLoss;
   double                takeProfit;
   datetime              openTime;
   double                spreadPoints;
   double                commission;
   uint                  retcode;
   string                retcodeDesc;
   string                errorMessage;
   double                requestedPrice;
   double                signedSlippagePoints;
   double                absSlippagePoints;
   double                slippagePriceUnits;
   double                signalToSubmitMs;
   double                submitToResponseMs;
   double                totalLatencyMs;
  };

//+------------------------------------------------------------------+
struct SExecutionGroupResult
  {
   bool                  allSucceeded;
   bool                  partialExecution;
   bool                  uncertainState;
   int                   requestedCount;
   int                   filledCount;
   SExecutionTradeFill   fills[P4_MAX_GROUP_TRADES];
   string                errorMessage;
  };

//+------------------------------------------------------------------+
void ResetManagedTrade(SManagedTrade &t)
  {
   t.tradeId           = 0;
   t.groupId           = 0;
   t.tradeIndexInGroup = 0;
   t.magicNumber       = 0;
   t.isBrokerOrder     = false;
   t.brokerOrderTicket = 0;
   t.brokerPositionId  = 0;
   t.brokerCloseDealId = 0;
   t.orderComment      = "";
   t.direction         = SIGNAL_NONE;
   t.lotSize           = 0.0;
   t.entryPrice        = 0.0;
   t.stopLoss          = 0.0;
   t.takeProfit        = 0.0;
   t.openTime          = 0;
   t.lastSwapDayIndex  = 0;
   t.entrySpreadPoints = 0.0;
   t.commission        = 0.0;
   t.swap              = 0.0;
   t.isOpen            = false;
   t.closeTime         = 0;
   t.closePrice        = 0.0;
   t.closeReason       = "";
   t.grossPL           = 0.0;
   t.netPL             = 0.0;
   t.floatingPL        = 0.0;
   t.requestedPrice           = 0.0;
   t.signedSlippagePoints     = 0.0;
   t.absSlippagePoints        = 0.0;
   t.slippagePriceUnits       = 0.0;
   t.signalToSubmitMs         = 0.0;
   t.submitToResponseMs       = 0.0;
   t.totalLatencyMs           = 0.0;
   t.execRetcode              = 0;
   t.partialClosedVolume      = 0.0;
   t.partialRealizedPL        = 0.0;
   t.externalStopModifiedCount = 0;
  }

//+------------------------------------------------------------------+
void ResetExecutionGroupResult(SExecutionGroupResult &res)
  {
   res.allSucceeded     = false;
   res.partialExecution = false;
   res.uncertainState   = false;
   res.requestedCount   = 0;
   res.filledCount      = 0;
   res.errorMessage     = "";
   for(int i = 0; i < P4_MAX_GROUP_TRADES; i++)
     {
      res.fills[i].success           = false;
      res.fills[i].uncertainResponse = false;
      res.fills[i].isPartialFill     = false;
      res.fills[i].tradeId           = 0;
      res.fills[i].groupId           = 0;
      res.fills[i].tradeIndexInGroup = 0;
      res.fills[i].orderTicket       = 0;
      res.fills[i].positionId        = 0;
      res.fills[i].dealTicket        = 0;
      res.fills[i].requestedLot      = 0.0;
      res.fills[i].filledLot         = 0.0;
      res.fills[i].fillPrice         = 0.0;
      res.fills[i].stopLoss          = 0.0;
      res.fills[i].takeProfit        = 0.0;
      res.fills[i].openTime          = 0;
      res.fills[i].spreadPoints      = 0.0;
      res.fills[i].commission        = 0.0;
      res.fills[i].retcode           = 0;
      res.fills[i].retcodeDesc       = "";
      res.fills[i].errorMessage      = "";
      res.fills[i].requestedPrice    = 0.0;
      res.fills[i].signedSlippagePoints = 0.0;
      res.fills[i].absSlippagePoints = 0.0;
      res.fills[i].slippagePriceUnits = 0.0;
      res.fills[i].signalToSubmitMs  = 0.0;
      res.fills[i].submitToResponseMs = 0.0;
      res.fills[i].totalLatencyMs    = 0.0;
     }
  }

#endif // __P4_EXECUTION_TYPES_MQH__
//+------------------------------------------------------------------+
