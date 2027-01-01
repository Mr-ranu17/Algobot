//+------------------------------------------------------------------+
//|                                           PersistenceManager.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   VERSION=4 state persistence (incl. broker IDs & daily baseline)|
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_PERSISTENCE_MANAGER_MQH__
#define __P4_PERSISTENCE_MANAGER_MQH__

#include "..\Execution\IExecutionEngine.mqh"
#include "..\Risk\PortfolioRiskManager.mqh"
#include "..\Reporting\PerformanceTracker.mqh"

//+------------------------------------------------------------------+
class CPersistenceManager
  {
private:
   string   m_stateFile;

   string   SerializeTradeLine(const SManagedTrade &t) const;
   bool     ParseTradeLine(const string line, SManagedTrade &outTrade) const;
   string   SerializeGroupLine(const SOpportunityGroup &g) const;
   bool     ParseGroupLine(const string line, SOpportunityGroup &outGrp) const;

public:
            CPersistenceManager(void);

   void     Init(const string folderPath);
   string   GetStateFilePath(void) const { return m_stateFile; }

   bool     SaveState(const IExecutionEngine &engine,
                      const CTradeGroupManager &groups,
                      const CPerformanceTracker &perf,
                      const CPortfolioRiskManager &portfolio,
                      const long magicNumber,
                      const datetime lastEvaluatedBarTime) const;

   bool     LoadState(IExecutionEngine &engine,
                      CTradeGroupManager &groups,
                      CPerformanceTracker &perf,
                      CPortfolioRiskManager &portfolio,
                      datetime &outLastEvaluatedBarTime) const;
  };

//+------------------------------------------------------------------+
CPersistenceManager::CPersistenceManager(void) : m_stateFile("") {}

//+------------------------------------------------------------------+
void CPersistenceManager::Init(const string folderPath)
  {
   m_stateFile = folderPath + "\\state.dat";
  }

//+------------------------------------------------------------------+
string CPersistenceManager::SerializeTradeLine(const SManagedTrade &t) const
  {
   string safeComment = t.orderComment;
   StringReplace(safeComment, "|", "_");
   StringReplace(safeComment, "\r", " ");
   StringReplace(safeComment, "\n", " ");

   return "OPEN_TRADE|" +
          IntegerToString(t.tradeId) + "|" +
          IntegerToString(t.groupId) + "|" +
          IntegerToString(t.tradeIndexInGroup) + "|" +
          IntegerToString((int)t.direction) + "|" +
          DoubleToString(t.lotSize, 8) + "|" +
          DoubleToString(t.entryPrice, 8) + "|" +
          DoubleToString(t.stopLoss, 8) + "|" +
          DoubleToString(t.takeProfit, 8) + "|" +
          IntegerToString((long)t.openTime) + "|" +
          IntegerToString(t.lastSwapDayIndex) + "|" +
          DoubleToString(t.entrySpreadPoints, 4) + "|" +
          DoubleToString(t.commission, 6) + "|" +
          DoubleToString(t.swap, 6) + "|" +
          IntegerToString(t.magicNumber) + "|" +
          IntegerToString(t.isBrokerOrder ? 1 : 0) + "|" +
          IntegerToString((long)t.brokerOrderTicket) + "|" +
          IntegerToString((long)t.brokerPositionId) + "|" +
          safeComment;
  }

//+------------------------------------------------------------------+
bool CPersistenceManager::ParseTradeLine(const string line, SManagedTrade &outTrade) const
  {
   string parts[];
   int count = StringSplit(line, '|', parts);
   if(count < 14 || parts[0] != "OPEN_TRADE")
      return false;

   ResetManagedTrade(outTrade);
   outTrade.tradeId           = StringToInteger(parts[1]);
   outTrade.groupId           = StringToInteger(parts[2]);
   outTrade.tradeIndexInGroup = (int)StringToInteger(parts[3]);
   outTrade.direction         = (ENUM_SIGNAL_DIRECTION)StringToInteger(parts[4]);
   outTrade.lotSize           = StringToDouble(parts[5]);
   outTrade.entryPrice        = StringToDouble(parts[6]);
   outTrade.stopLoss          = StringToDouble(parts[7]);
   outTrade.takeProfit        = StringToDouble(parts[8]);
   outTrade.openTime          = (datetime)StringToInteger(parts[9]);
   outTrade.lastSwapDayIndex  = (int)StringToInteger(parts[10]);
   outTrade.entrySpreadPoints = StringToDouble(parts[11]);
   outTrade.commission        = StringToDouble(parts[12]);
   outTrade.swap              = StringToDouble(parts[13]);

   if(count >= 19)
     {
      outTrade.magicNumber       = StringToInteger(parts[14]);
      outTrade.isBrokerOrder     = (StringToInteger(parts[15]) != 0);
      outTrade.brokerOrderTicket = (ulong)StringToInteger(parts[16]);
      outTrade.brokerPositionId  = (ulong)StringToInteger(parts[17]);
      outTrade.orderComment      = parts[18];
     }

   outTrade.isOpen     = true;
   outTrade.floatingPL = -outTrade.commission + outTrade.swap;
   return true;
  }

//+------------------------------------------------------------------+
string CPersistenceManager::SerializeGroupLine(const SOpportunityGroup &g) const
  {
   string s = "PENDING_GROUP|" +
              IntegerToString(g.opportunityId) + "|" +
              IntegerToString((int)g.direction) + "|" +
              IntegerToString((long)g.signalCandleTime) + "|" +
              IntegerToString((long)g.entryTime) + "|" +
              IntegerToString(g.pullbackUsed ? 1 : 0) + "|" +
              IntegerToString(g.pullbackBarsWaited) + "|" +
              DoubleToString(g.emaValue, 8) + "|" +
              DoubleToString(g.previousEMA, 8) + "|" +
              DoubleToString(g.previousClose, 8) + "|" +
              DoubleToString(g.latestClose, 8) + "|" +
              DoubleToString(g.crossoverHigh, 8) + "|" +
              DoubleToString(g.crossoverLow, 8) + "|" +
              DoubleToString(g.dynamicBuffer, 8) + "|" +
              DoubleToString(g.stopLoss, 8) + "|" +
              IntegerToString(g.expectedTradeCount) + "|" +
              DoubleToString(g.plannedGroupRisk, 6) + "|" +
              DoubleToString(g.portfolioOpenRiskAtEntry, 6) + "|" +
              DoubleToString(g.actualGroupGrossPL, 6) + "|" +
              DoubleToString(g.actualGroupCommission, 6) + "|" +
              DoubleToString(g.actualGroupSwap, 6) + "|" +
              DoubleToString(g.actualGroupNetPL, 6) + "|" +
              IntegerToString((long)g.closeTime) + "|" +
              IntegerToString(g.closedTradesCount) + "|" +
              DoubleToString(g.crossoverBody, 6) + "|" +
              DoubleToString(g.bodyToRangeRatio, 6) + "|" +
              DoubleToString(g.rangeToATRRatio, 6) + "|" +
              g.prevCandleDir + "|" +
              DoubleToString(g.atr14, 6) + "|" +
              DoubleToString(g.atrRelRatio, 6) + "|" +
              DoubleToString(g.entryToEMA_ATR, 6) + "|" +
              DoubleToString(g.emaSlopeN, 6) + "|" +
              DoubleToString(g.m15Close, 6) + "|" +
              DoubleToString(g.m15EMA50, 6) + "|" +
              DoubleToString(g.h1Close, 6) + "|" +
              DoubleToString(g.h1EMA50, 6) + "|" +
              IntegerToString(g.magicNumber) + "|" +
              IntegerToString((int)g.executionMode) + "|" +
              IntegerToString(g.partialFillDetected ? 1 : 0);

   for(int i = 0; i < g.expectedTradeCount && i < P4_MAX_GROUP_TRADES; i++)
     {
      s += "|" + IntegerToString(g.tradeIds[i]) +
           ";" + DoubleToString(g.entryPrices[i], 8) +
           ";" + DoubleToString(g.takeProfits[i], 8) +
           ";" + DoubleToString(g.lotSizes[i], 8) +
           ";" + IntegerToString((long)g.brokerPositionIds[i]) +
           ";" + IntegerToString((long)g.brokerOrderTickets[i]);
     }
   return s;
  }

//+------------------------------------------------------------------+
bool CPersistenceManager::ParseGroupLine(const string line, SOpportunityGroup &outGrp) const
  {
   string parts[];
   int count = StringSplit(line, '|', parts);
   if(count < 36 || parts[0] != "PENDING_GROUP")
      return false;

   ResetOpportunityGroup(outGrp);
   outGrp.opportunityId             = StringToInteger(parts[1]);
   outGrp.direction                 = (ENUM_SIGNAL_DIRECTION)StringToInteger(parts[2]);
   outGrp.signalCandleTime          = (datetime)StringToInteger(parts[3]);
   outGrp.entryTime                 = (datetime)StringToInteger(parts[4]);
   outGrp.pullbackUsed              = (StringToInteger(parts[5]) != 0);
   outGrp.pullbackBarsWaited        = (int)StringToInteger(parts[6]);
   outGrp.emaValue                  = StringToDouble(parts[7]);
   outGrp.previousEMA               = StringToDouble(parts[8]);
   outGrp.previousClose             = StringToDouble(parts[9]);
   outGrp.latestClose               = StringToDouble(parts[10]);
   outGrp.crossoverHigh             = StringToDouble(parts[11]);
   outGrp.crossoverLow              = StringToDouble(parts[12]);
   outGrp.dynamicBuffer             = StringToDouble(parts[13]);
   outGrp.stopLoss                  = StringToDouble(parts[14]);
   outGrp.expectedTradeCount        = (int)StringToInteger(parts[15]);
   outGrp.plannedGroupRisk          = StringToDouble(parts[16]);
   outGrp.portfolioOpenRiskAtEntry  = StringToDouble(parts[17]);
   outGrp.actualGroupGrossPL        = StringToDouble(parts[18]);
   outGrp.actualGroupCommission     = StringToDouble(parts[19]);
   outGrp.actualGroupSwap           = StringToDouble(parts[20]);
   outGrp.actualGroupNetPL          = StringToDouble(parts[21]);
   outGrp.closeTime                 = (datetime)StringToInteger(parts[22]);
   outGrp.closedTradesCount         = (int)StringToInteger(parts[23]);
   outGrp.crossoverBody             = StringToDouble(parts[24]);
   outGrp.bodyToRangeRatio          = StringToDouble(parts[25]);
   outGrp.rangeToATRRatio           = StringToDouble(parts[26]);
   outGrp.prevCandleDir             = parts[27];
   outGrp.atr14                     = StringToDouble(parts[28]);
   outGrp.atrRelRatio               = StringToDouble(parts[29]);
   outGrp.entryToEMA_ATR            = StringToDouble(parts[30]);
   outGrp.emaSlopeN                 = StringToDouble(parts[31]);
   outGrp.m15Close                  = StringToDouble(parts[32]);
   outGrp.m15EMA50                  = StringToDouble(parts[33]);
   outGrp.h1Close                   = StringToDouble(parts[34]);
   outGrp.h1EMA50                   = StringToDouble(parts[35]);

   int tradeStartIdx = 36;
   if(count >= 39 && StringFind(parts[36], ";") < 0)
     {
      outGrp.magicNumber         = StringToInteger(parts[36]);
      outGrp.executionMode       = (ENUM_EXECUTION_MODE)StringToInteger(parts[37]);
      outGrp.partialFillDetected = (StringToInteger(parts[38]) != 0);
      tradeStartIdx              = 39;
     }

   for(int i = 0; i < outGrp.expectedTradeCount && (tradeStartIdx + i) < count && i < P4_MAX_GROUP_TRADES; i++)
     {
      string sub[];
      int subCount = StringSplit(parts[tradeStartIdx + i], ';', sub);
      if(subCount >= 4)
        {
         outGrp.tradeIds[i]    = StringToInteger(sub[0]);
         outGrp.entryPrices[i] = StringToDouble(sub[1]);
         outGrp.takeProfits[i] = StringToDouble(sub[2]);
         outGrp.lotSizes[i]    = StringToDouble(sub[3]);
        }
      if(subCount >= 6)
        {
         outGrp.brokerPositionIds[i]  = (ulong)StringToInteger(sub[4]);
         outGrp.brokerOrderTickets[i] = (ulong)StringToInteger(sub[5]);
        }
     }
   return true;
  }

//+------------------------------------------------------------------+
bool CPersistenceManager::SaveState(const IExecutionEngine &engine,
                                    const CTradeGroupManager &groups,
                                    const CPerformanceTracker &perf,
                                    const CPortfolioRiskManager &portfolio,
                                    const long magicNumber,
                                    const datetime lastEvaluatedBarTime) const
  {
   int handle = FileOpen(m_stateFile, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   SPerformanceStats st;
   perf.GetStats(st);

   string rejectSafe = st.lastRejectionReason;
   StringReplace(rejectSafe, "\r", " ");
   StringReplace(rejectSafe, "\n", " ");

   FileWriteString(handle, "VERSION=4\r\n");
   FileWriteString(handle, "EXEC_MODE=" + IntegerToString((int)engine.GetMode()) + "\r\n");
   FileWriteString(handle, "MAGIC_NUMBER=" + IntegerToString(magicNumber) + "\r\n");
   FileWriteString(handle, "DAY_KEY=" + IntegerToString(portfolio.GetCurrentDayKey()) + "\r\n");
   FileWriteString(handle, "DAY_START_REALIZED_PL=" + DoubleToString(portfolio.GetDayStartRealizedNetPL(), 6) + "\r\n");
   FileWriteString(handle, "NEXT_OPP_ID=" + IntegerToString(groups.GetNextOpportunityId()) + "\r\n");
   FileWriteString(handle, "NEXT_TRADE_ID=" + IntegerToString(engine.GetNextTradeId()) + "\r\n");
   FileWriteString(handle, "LAST_BAR_TIME=" + IntegerToString((long)lastEvaluatedBarTime) + "\r\n");
   FileWriteString(handle, "CONSEC_LOSSES=" + IntegerToString(groups.GetConsecutiveLosingGroups()) + "\r\n");
   FileWriteString(handle, "IS_STOPPED=" + IntegerToString(groups.IsStoppedByLossLimit() ? 1 : 0) + "\r\n");
   FileWriteString(handle, "TOTAL_OPPS=" + IntegerToString(st.totalOpportunities) + "\r\n");
   FileWriteString(handle, "ACCEPTED_OPPS=" + IntegerToString(st.acceptedOpportunities) + "\r\n");
   FileWriteString(handle, "REJECTED_OPPS=" + IntegerToString(st.rejectedOpportunities) + "\r\n");
   FileWriteString(handle, "WIN_OPPS=" + IntegerToString(st.winningOpportunities) + "\r\n");
   FileWriteString(handle, "LOSS_OPPS=" + IntegerToString(st.losingOpportunities) + "\r\n");
   FileWriteString(handle, "BE_OPPS=" + IntegerToString(st.breakevenOpportunities) + "\r\n");
   FileWriteString(handle, "CLOSED_TRADES=" + IntegerToString(st.closedSimulatedPositions) + "\r\n");
   FileWriteString(handle, "GROSS_PL=" + DoubleToString(st.totalRealizedGrossPL, 6) + "\r\n");
   FileWriteString(handle, "NET_PL=" + DoubleToString(st.totalRealizedNetPL, 6) + "\r\n");
   FileWriteString(handle, "COMMISSION=" + DoubleToString(st.totalCommission, 6) + "\r\n");
   FileWriteString(handle, "SWAP=" + DoubleToString(st.totalSwap, 6) + "\r\n");
   FileWriteString(handle, "PEAK_EQUITY=" + DoubleToString(st.peakEquityPL, 6) + "\r\n");
   FileWriteString(handle, "MAX_DD=" + DoubleToString(st.maxDrawdownMoney, 6) + "\r\n");
   FileWriteString(handle, "PEAK_CLOSED=" + DoubleToString(st.peakClosedPL, 6) + "\r\n");
   FileWriteString(handle, "MAX_CLOSED_DD=" + DoubleToString(st.maxClosedDrawdownMoney, 6) + "\r\n");
   FileWriteString(handle, "RECONCILED_GROUP_NET_PL=" + DoubleToString(perf.GetReconciledGroupNetPL(), 6) + "\r\n");
   FileWriteString(handle, "LAST_SIG_DIR=" + IntegerToString((int)st.lastSignalDirection) + "\r\n");
   FileWriteString(handle, "LAST_SIG_TIME=" + IntegerToString((long)st.lastSignalTime) + "\r\n");
   FileWriteString(handle, "LAST_REJECT=" + rejectSafe + "\r\n");

   int pendingCount = groups.GetPendingGroupCount();
   for(int i = 0; i < pendingCount; i++)
     {
      SOpportunityGroup grp;
      if(groups.GetPendingGroup(i, grp))
         FileWriteString(handle, SerializeGroupLine(grp) + "\r\n");
     }

   int openCount = engine.GetOpenTradeCount();
   for(int i = 0; i < openCount; i++)
     {
      SManagedTrade t;
      if(engine.GetOpenTrade(i, t))
         FileWriteString(handle, SerializeTradeLine(t) + "\r\n");
     }

   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
bool CPersistenceManager::LoadState(IExecutionEngine &engine,
                                    CTradeGroupManager &groups,
                                    CPerformanceTracker &perf,
                                    CPortfolioRiskManager &portfolio,
                                    datetime &outLastEvaluatedBarTime) const
  {
   outLastEvaluatedBarTime = 0;
   if(!FileIsExist(m_stateFile))
      return false;

   int handle = FileOpen(m_stateFile, FILE_READ | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   long nextOppId        = 1;
   long nextTradeId      = 1;
   int  consecLosses     = 0;
   bool isStopped        = false;
   double reconciledNet  = 0.0;
   int  dayKey           = 0;
   double dayStartNetPL  = 0.0;

   SPerformanceStats st;
   perf.GetStats(st);

   engine.ClearOpenTrades();
   groups.ClearPendingGroups();

   while(!FileIsEnding(handle))
     {
      string line = FileReadString(handle);
      StringTrimRight(line);
      if(line == "") continue;

      if(StringFind(line, "OPEN_TRADE|") == 0)
        {
         SManagedTrade t;
         if(ParseTradeLine(line, t))
            engine.RestoreOpenTrade(t);
         continue;
        }

      if(StringFind(line, "PENDING_GROUP|") == 0)
        {
         SOpportunityGroup g;
         if(ParseGroupLine(line, g))
            groups.RestorePendingGroup(g);
         continue;
        }

      int eqPos = StringFind(line, "=");
      if(eqPos <= 0) continue;

      string key = StringSubstr(line, 0, eqPos);
      string val = StringSubstr(line, eqPos + 1);

      if(key == "DAY_KEY")                  dayKey = (int)StringToInteger(val);
      else if(key == "DAY_START_REALIZED_PL") dayStartNetPL = StringToDouble(val);
      else if(key == "NEXT_OPP_ID")         nextOppId = StringToInteger(val);
      else if(key == "NEXT_TRADE_ID")       nextTradeId = StringToInteger(val);
      else if(key == "LAST_BAR_TIME")       outLastEvaluatedBarTime = (datetime)StringToInteger(val);
      else if(key == "CONSEC_LOSSES")       consecLosses = (int)StringToInteger(val);
      else if(key == "IS_STOPPED")          isStopped = (StringToInteger(val) != 0);
      else if(key == "TOTAL_OPPS")          st.totalOpportunities = (int)StringToInteger(val);
      else if(key == "ACCEPTED_OPPS")       st.acceptedOpportunities = (int)StringToInteger(val);
      else if(key == "REJECTED_OPPS")       st.rejectedOpportunities = (int)StringToInteger(val);
      else if(key == "WIN_OPPS")            st.winningOpportunities = (int)StringToInteger(val);
      else if(key == "LOSS_OPPS")           st.losingOpportunities = (int)StringToInteger(val);
      else if(key == "BE_OPPS")             st.breakevenOpportunities = (int)StringToInteger(val);
      else if(key == "CLOSED_TRADES")       st.closedSimulatedPositions = (int)StringToInteger(val);
      else if(key == "GROSS_PL")            st.totalRealizedGrossPL = StringToDouble(val);
      else if(key == "NET_PL")              st.totalRealizedNetPL = StringToDouble(val);
      else if(key == "COMMISSION")          st.totalCommission = StringToDouble(val);
      else if(key == "SWAP")                st.totalSwap = StringToDouble(val);
      else if(key == "PEAK_EQUITY")         st.peakEquityPL = StringToDouble(val);
      else if(key == "MAX_DD")              st.maxDrawdownMoney = StringToDouble(val);
      else if(key == "PEAK_CLOSED")         st.peakClosedPL = StringToDouble(val);
      else if(key == "MAX_CLOSED_DD")       st.maxClosedDrawdownMoney = StringToDouble(val);
      else if(key == "RECONCILED_GROUP_NET_PL") reconciledNet = StringToDouble(val);
      else if(key == "LAST_SIG_DIR")        st.lastSignalDirection = (ENUM_SIGNAL_DIRECTION)StringToInteger(val);
      else if(key == "LAST_SIG_TIME")       st.lastSignalTime = (datetime)StringToInteger(val);
      else if(key == "LAST_REJECT")         st.lastRejectionReason = val;
     }

   FileClose(handle);

   engine.SetNextTradeId(nextTradeId);
   groups.Init(groups.GetMaxConsecutiveLosingGroups(), nextOppId, consecLosses, isStopped);
   perf.SetStats(st);
   perf.SetReconciledGroupNetPL(reconciledNet);
   portfolio.RestoreDailyBaseline(dayKey, dayStartNetPL);
   return true;
  }

#endif // __P4_PERSISTENCE_MANAGER_MQH__
//+------------------------------------------------------------------+
