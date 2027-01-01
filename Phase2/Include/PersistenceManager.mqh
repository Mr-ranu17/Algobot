//+------------------------------------------------------------------+
//|                                           PersistenceManager.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|    Extended diagnostic CSV logging & restart state persistence   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __PERSISTENCE_MANAGER_MQH__
#define __PERSISTENCE_MANAGER_MQH__

#include "PerformanceTracker.mqh"

//+------------------------------------------------------------------+
//| Class CPersistenceManager                                        |
//| Persists Phase 2 opportunities, trades, events, and live state.  |
//+------------------------------------------------------------------+
class CPersistenceManager
  {
private:
   string   m_folder;
   string   m_oppFile;
   string   m_tradesFile;
   string   m_eventsFile;
   string   m_stateFile;
   int      m_priceDigits;

   string   SanitizePathToken(const string raw) const;
   string   EscapeCsv(const string raw) const;
   string   FormatTime(const datetime dt) const;
   string   JoinDoubles(const double &arr[], const int count, const int digits) const;
   bool     EnsureCsvHeader(const string filePath, const string headerLine) const;

   bool     ParseTradeLine(const string line, SSimTrade &outTrade) const;
   bool     ParseGroupLine(const string line, SOpportunityGroup &outGrp) const;
   string   SerializeTradeLine(const SSimTrade &t) const;
   string   SerializeGroupLine(const SOpportunityGroup &g) const;

public:
            CPersistenceManager(void);

   bool     Init(const string symbol, const ENUM_TIMEFRAMES timeframe);

   bool     LogOpportunity(const SOpportunityGroup &grp) const;
   bool     LogClosedTrade(const SSimTrade &trade) const;
   bool     LogEvent(const string eventType, const long opportunityId, const string details) const;

   bool     SaveState(const CPaperTradingEngine &engine,
                      const CTradeGroupManager &groups,
                      const CPerformanceTracker &perf,
                      const datetime lastEvaluatedBarTime) const;

   bool     LoadState(CPaperTradingEngine &engine,
                      CTradeGroupManager &groups,
                      CPerformanceTracker &perf,
                      datetime &outLastEvaluatedBarTime) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPersistenceManager::CPersistenceManager(void)
   : m_folder(""),
     m_oppFile(""),
     m_tradesFile(""),
     m_eventsFile(""),
     m_stateFile(""),
     m_priceDigits(2)
  {
  }

//+------------------------------------------------------------------+
//| Replace characters unsafe for Windows paths                      |
//+------------------------------------------------------------------+
string CPersistenceManager::SanitizePathToken(const string raw) const
  {
   string out = raw;
   string bad[] = {"\\", "/", ":", "*", "?", "\"", "<", ">", "|", " "};
   for(int i = 0; i < ArraySize(bad); i++)
      StringReplace(out, bad[i], "_");
   return out;
  }

//+------------------------------------------------------------------+
//| Escape CSV field cleanly                                         |
//+------------------------------------------------------------------+
string CPersistenceManager::EscapeCsv(const string raw) const
  {
   string val = raw;
   StringReplace(val, "\"", "\"\"");
   StringReplace(val, "\r", " ");
   StringReplace(val, "\n", " ");
   if(StringFind(val, ",") >= 0 || StringFind(val, "\"") >= 0)
      return "\"" + val + "\"";
   return val;
  }

//+------------------------------------------------------------------+
//| Format datetime consistently for CSV                             |
//+------------------------------------------------------------------+
string CPersistenceManager::FormatTime(const datetime dt) const
  {
   if(dt <= 0) return "";
   return TimeToString(dt, TIME_DATE | TIME_MINUTES | TIME_SECONDS);
  }

//+------------------------------------------------------------------+
//| Join array of doubles with semicolon delimiter                   |
//+------------------------------------------------------------------+
string CPersistenceManager::JoinDoubles(const double &arr[], const int count, const int digits) const
  {
   string s = "";
   for(int i = 0; i < count; i++)
     {
      if(i > 0) s += ";";
      s += DoubleToString(arr[i], digits);
     }
   return s;
  }

//+------------------------------------------------------------------+
//| Write CSV header if file does not yet exist or is empty          |
//+------------------------------------------------------------------+
bool CPersistenceManager::EnsureCsvHeader(const string filePath, const string headerLine) const
  {
   int handle = FileOpen(filePath, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
     {
      Print("[PersistenceManager] Failed to open file ", filePath, " Error=", GetLastError());
      return false;
     }

   if(FileSize(handle) == 0)
      FileWriteString(handle, headerLine + "\r\n");

   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
//| Initialize Phase 2 log folder and CSV headers                    |
//+------------------------------------------------------------------+
bool CPersistenceManager::Init(const string symbol, const ENUM_TIMEFRAMES timeframe)
  {
   m_priceDigits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(m_priceDigits <= 0) m_priceDigits = 2;

   string scope = SanitizePathToken(symbol) + "_" + EnumToString(timeframe);
   m_folder     = "XAUUSD_EMA50_Phase2\\" + scope;

   FolderCreate("XAUUSD_EMA50_Phase2");
   FolderCreate(m_folder);

   m_oppFile    = m_folder + "\\opportunities.csv";
   m_tradesFile = m_folder + "\\trades.csv";
   m_eventsFile = m_folder + "\\events.csv";
   m_stateFile  = m_folder + "\\state.dat";

   bool ok = true;
   ok &= EnsureCsvHeader(m_oppFile,
                         "OpportunityID,Direction,SignalCandleTime,EntryTime,EMA50_Latest,EMA50_Previous,"
                         "PrevClose,LatestClose,CrossoverHigh,CrossoverLow,CrossoverBody,BodyToRangeRatio,"
                         "PrevCandleDir,ATR14,ATRRelRatio,EMASlopeN,M15_Close,M15_EMA50,H1_Close,H1_EMA50,"
                         "DynamicBuffer,EntryPrices,StopLoss,TakeProfits,LotSizes,PlannedGroupRisk,"
                         "ActualGroupGrossPL,ActualGroupNetPL,GroupCloseTime,ResultClass,"
                         "ConsecutiveLossCount,RejectionReason");

   ok &= EnsureCsvHeader(m_tradesFile,
                         "TradeID,GroupID,TradeIndex,Direction,LotSize,OpenTime,EntryPrice,"
                         "StopLoss,TakeProfit,EntrySpreadPoints,Commission,CloseTime,ClosePrice,"
                         "CloseReason,GrossPL,NetPL");

   ok &= EnsureCsvHeader(m_eventsFile, "Timestamp,EventType,OpportunityID,Details");
   return ok;
  }

//+------------------------------------------------------------------+
//| Append finalized or rejected opportunity row to opportunities.csv|
//+------------------------------------------------------------------+
bool CPersistenceManager::LogOpportunity(const SOpportunityGroup &grp) const
  {
   int handle = FileOpen(m_oppFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   FileSeek(handle, 0, SEEK_END);

   int n = grp.expectedTradeCount;
   string entriesStr = JoinDoubles(grp.entryPrices, n, m_priceDigits);
   string tpsStr     = JoinDoubles(grp.takeProfits, n, m_priceDigits);
   string lotsStr    = JoinDoubles(grp.lotSizes, n, 2);

   string row =
      IntegerToString(grp.opportunityId) + "," +
      SignalDirectionToString(grp.direction) + "," +
      EscapeCsv(FormatTime(grp.signalCandleTime)) + "," +
      EscapeCsv(FormatTime(grp.entryTime)) + "," +
      DoubleToString(grp.emaValue, m_priceDigits + 2) + "," +
      DoubleToString(grp.previousEMA, m_priceDigits + 2) + "," +
      DoubleToString(grp.previousClose, m_priceDigits) + "," +
      DoubleToString(grp.latestClose, m_priceDigits) + "," +
      DoubleToString(grp.crossoverHigh, m_priceDigits) + "," +
      DoubleToString(grp.crossoverLow, m_priceDigits) + "," +
      DoubleToString(grp.crossoverBody, m_priceDigits) + "," +
      DoubleToString(grp.bodyToRangeRatio, 4) + "," +
      EscapeCsv(grp.prevCandleDir) + "," +
      DoubleToString(grp.atr14, m_priceDigits + 2) + "," +
      DoubleToString(grp.atrRelRatio, 4) + "," +
      DoubleToString(grp.emaSlopeN, m_priceDigits + 2) + "," +
      DoubleToString(grp.m15Close, m_priceDigits) + "," +
      DoubleToString(grp.m15EMA50, m_priceDigits + 2) + "," +
      DoubleToString(grp.h1Close, m_priceDigits) + "," +
      DoubleToString(grp.h1EMA50, m_priceDigits + 2) + "," +
      DoubleToString(grp.dynamicBuffer, m_priceDigits) + "," +
      EscapeCsv(entriesStr) + "," +
      DoubleToString(grp.stopLoss, m_priceDigits) + "," +
      EscapeCsv(tpsStr) + "," +
      EscapeCsv(lotsStr) + "," +
      DoubleToString(grp.plannedGroupRisk, 2) + "," +
      DoubleToString(grp.actualGroupGrossPL, 2) + "," +
      DoubleToString(grp.actualGroupNetPL, 2) + "," +
      EscapeCsv(FormatTime(grp.closeTime)) + "," +
      GroupResultToString(grp.resultClass) + "," +
      IntegerToString(grp.consecutiveLossCountAfter) + "," +
      EscapeCsv(grp.rejectionReason);

   FileWriteString(handle, row + "\r\n");
   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
//| Append closed simulated trade to trades.csv                      |
//+------------------------------------------------------------------+
bool CPersistenceManager::LogClosedTrade(const SSimTrade &trade) const
  {
   int handle = FileOpen(m_tradesFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   FileSeek(handle, 0, SEEK_END);

   string row =
      IntegerToString(trade.tradeId) + "," +
      IntegerToString(trade.groupId) + "," +
      IntegerToString(trade.tradeIndexInGroup) + "," +
      SignalDirectionToString(trade.direction) + "," +
      DoubleToString(trade.lotSize, 2) + "," +
      EscapeCsv(FormatTime(trade.openTime)) + "," +
      DoubleToString(trade.entryPrice, m_priceDigits) + "," +
      DoubleToString(trade.stopLoss, m_priceDigits) + "," +
      DoubleToString(trade.takeProfit, m_priceDigits) + "," +
      DoubleToString(trade.entrySpreadPoints, 1) + "," +
      DoubleToString(trade.commission, 2) + "," +
      EscapeCsv(FormatTime(trade.closeTime)) + "," +
      DoubleToString(trade.closePrice, m_priceDigits) + "," +
      EscapeCsv(trade.closeReason) + "," +
      DoubleToString(trade.grossPL, 2) + "," +
      DoubleToString(trade.netPL, 2);

   FileWriteString(handle, row + "\r\n");
   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
//| Append lifecycle event to events.csv                             |
//+------------------------------------------------------------------+
bool CPersistenceManager::LogEvent(const string eventType, const long opportunityId, const string details) const
  {
   int handle = FileOpen(m_eventsFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   FileSeek(handle, 0, SEEK_END);

   datetime now = TimeCurrent();
   if(now <= 0) now = TimeLocal();

   string row =
      EscapeCsv(FormatTime(now)) + "," +
      EscapeCsv(eventType) + "," +
      IntegerToString(opportunityId) + "," +
      EscapeCsv(details);

   FileWriteString(handle, row + "\r\n");
   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
//| Serialize an open trade into a pipe-delimited record             |
//+------------------------------------------------------------------+
string CPersistenceManager::SerializeTradeLine(const SSimTrade &t) const
  {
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
          DoubleToString(t.entrySpreadPoints, 4) + "|" +
          DoubleToString(t.commission, 6);
  }

//+------------------------------------------------------------------+
//| Parse a serialized open trade record                             |
//+------------------------------------------------------------------+
bool CPersistenceManager::ParseTradeLine(const string line, SSimTrade &outTrade) const
  {
   string parts[];
   int count = StringSplit(line, '|', parts);
   if(count < 12 || parts[0] != "OPEN_TRADE")
      return false;

   outTrade.tradeId           = StringToInteger(parts[1]);
   outTrade.groupId           = StringToInteger(parts[2]);
   outTrade.tradeIndexInGroup = (int)StringToInteger(parts[3]);
   outTrade.direction         = (ENUM_SIGNAL_DIRECTION)StringToInteger(parts[4]);
   outTrade.lotSize           = StringToDouble(parts[5]);
   outTrade.entryPrice        = StringToDouble(parts[6]);
   outTrade.stopLoss          = StringToDouble(parts[7]);
   outTrade.takeProfit        = StringToDouble(parts[8]);
   outTrade.openTime          = (datetime)StringToInteger(parts[9]);
   outTrade.entrySpreadPoints = StringToDouble(parts[10]);
   outTrade.commission        = StringToDouble(parts[11]);
   outTrade.isOpen            = true;
   outTrade.closeTime         = 0;
   outTrade.closePrice        = 0.0;
   outTrade.closeReason       = "";
   outTrade.grossPL           = 0.0;
   outTrade.netPL             = 0.0;
   outTrade.floatingPL        = -outTrade.commission;
   return true;
  }

//+------------------------------------------------------------------+
//| Serialize a pending group into a pipe-delimited record           |
//+------------------------------------------------------------------+
string CPersistenceManager::SerializeGroupLine(const SOpportunityGroup &g) const
  {
   string s = "PENDING_GROUP|" +
              IntegerToString(g.opportunityId) + "|" +
              IntegerToString((int)g.direction) + "|" +
              IntegerToString((long)g.signalCandleTime) + "|" +
              IntegerToString((long)g.entryTime) + "|" +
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
              DoubleToString(g.actualGroupGrossPL, 6) + "|" +
              DoubleToString(g.actualGroupNetPL, 6) + "|" +
              IntegerToString((long)g.closeTime) + "|" +
              IntegerToString(g.closedTradesCount) + "|" +
              DoubleToString(g.crossoverBody, 6) + "|" +
              DoubleToString(g.bodyToRangeRatio, 6) + "|" +
              g.prevCandleDir + "|" +
              DoubleToString(g.atr14, 6) + "|" +
              DoubleToString(g.atrRelRatio, 6) + "|" +
              DoubleToString(g.emaSlopeN, 6) + "|" +
              DoubleToString(g.m15Close, 6) + "|" +
              DoubleToString(g.m15EMA50, 6) + "|" +
              DoubleToString(g.h1Close, 6) + "|" +
              DoubleToString(g.h1EMA50, 6);

   for(int i = 0; i < g.expectedTradeCount && i < MAX_GROUP_TRADES; i++)
     {
      s += "|" + IntegerToString(g.tradeIds[i]) +
           ";" + DoubleToString(g.entryPrices[i], 8) +
           ";" + DoubleToString(g.takeProfits[i], 8) +
           ";" + DoubleToString(g.lotSizes[i], 8);
     }
   return s;
  }

//+------------------------------------------------------------------+
//| Parse a serialized pending group record                          |
//+------------------------------------------------------------------+
bool CPersistenceManager::ParseGroupLine(const string line, SOpportunityGroup &outGrp) const
  {
   string parts[];
   int count = StringSplit(line, '|', parts);
   if(count < 29 || parts[0] != "PENDING_GROUP")
      return false;

   outGrp.opportunityId             = StringToInteger(parts[1]);
   outGrp.direction                 = (ENUM_SIGNAL_DIRECTION)StringToInteger(parts[2]);
   outGrp.signalCandleTime          = (datetime)StringToInteger(parts[3]);
   outGrp.entryTime                 = (datetime)StringToInteger(parts[4]);
   outGrp.emaValue                  = StringToDouble(parts[5]);
   outGrp.previousEMA               = StringToDouble(parts[6]);
   outGrp.previousClose             = StringToDouble(parts[7]);
   outGrp.latestClose               = StringToDouble(parts[8]);
   outGrp.crossoverHigh             = StringToDouble(parts[9]);
   outGrp.crossoverLow              = StringToDouble(parts[10]);
   outGrp.dynamicBuffer             = StringToDouble(parts[11]);
   outGrp.stopLoss                  = StringToDouble(parts[12]);
   outGrp.expectedTradeCount        = (int)StringToInteger(parts[13]);
   outGrp.plannedGroupRisk          = StringToDouble(parts[14]);
   outGrp.actualGroupGrossPL        = StringToDouble(parts[15]);
   outGrp.actualGroupNetPL          = StringToDouble(parts[16]);
   outGrp.closeTime                 = (datetime)StringToInteger(parts[17]);
   outGrp.closedTradesCount         = (int)StringToInteger(parts[18]);
   outGrp.crossoverBody             = StringToDouble(parts[19]);
   outGrp.bodyToRangeRatio          = StringToDouble(parts[20]);
   outGrp.prevCandleDir             = parts[21];
   outGrp.atr14                     = StringToDouble(parts[22]);
   outGrp.atrRelRatio               = StringToDouble(parts[23]);
   outGrp.emaSlopeN                 = StringToDouble(parts[24]);
   outGrp.m15Close                  = StringToDouble(parts[25]);
   outGrp.m15EMA50                  = StringToDouble(parts[26]);
   outGrp.h1Close                   = StringToDouble(parts[27]);
   outGrp.h1EMA50                   = StringToDouble(parts[28]);
   outGrp.resultClass               = GROUP_PENDING;
   outGrp.consecutiveLossCountAfter = 0;
   outGrp.rejectionReason           = "";

   for(int i = 0; i < MAX_GROUP_TRADES; i++)
     {
      outGrp.tradeIds[i]    = 0;
      outGrp.entryPrices[i] = 0.0;
      outGrp.takeProfits[i] = 0.0;
      outGrp.lotSizes[i]    = 0.0;
     }

   for(int i = 0; i < outGrp.expectedTradeCount && (29 + i) < count && i < MAX_GROUP_TRADES; i++)
     {
      string sub[];
      if(StringSplit(parts[29 + i], ';', sub) == 4)
        {
         outGrp.tradeIds[i]    = StringToInteger(sub[0]);
         outGrp.entryPrices[i] = StringToDouble(sub[1]);
         outGrp.takeProfits[i] = StringToDouble(sub[2]);
         outGrp.lotSizes[i]    = StringToDouble(sub[3]);
        }
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Persist state snapshot across terminal restarts                  |
//+------------------------------------------------------------------+
bool CPersistenceManager::SaveState(const CPaperTradingEngine &engine,
                                    const CTradeGroupManager &groups,
                                    const CPerformanceTracker &perf,
                                    const datetime lastEvaluatedBarTime) const
  {
   int handle = FileOpen(m_stateFile, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
     {
      Print("[PersistenceManager] Failed to write state file. Error=", GetLastError());
      return false;
     }

   SPerformanceStats st;
   perf.GetStats(st);

   string rejectSafe = st.lastRejectionReason;
   StringReplace(rejectSafe, "\r", " ");
   StringReplace(rejectSafe, "\n", " ");

   FileWriteString(handle, "VERSION=2\r\n");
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
   FileWriteString(handle, "PEAK_EQUITY=" + DoubleToString(st.peakEquityPL, 6) + "\r\n");
   FileWriteString(handle, "MAX_DD=" + DoubleToString(st.maxDrawdownMoney, 6) + "\r\n");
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
      SSimTrade t;
      if(engine.GetOpenTrade(i, t))
         FileWriteString(handle, SerializeTradeLine(t) + "\r\n");
     }

   FileClose(handle);
   return true;
  }

//+------------------------------------------------------------------+
//| Load persisted state snapshot on non-tester startup              |
//+------------------------------------------------------------------+
bool CPersistenceManager::LoadState(CPaperTradingEngine &engine,
                                    CTradeGroupManager &groups,
                                    CPerformanceTracker &perf,
                                    datetime &outLastEvaluatedBarTime) const
  {
   outLastEvaluatedBarTime = 0;

   if(!FileIsExist(m_stateFile))
      return false;

   int handle = FileOpen(m_stateFile, FILE_READ | FILE_TXT | FILE_ANSI);
   if(handle == INVALID_HANDLE)
      return false;

   long nextOppId         = 1;
   long nextTradeId       = 1;
   int  consecLosses      = 0;
   bool isStopped         = false;
   double reconciledNet   = 0.0;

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
         SSimTrade t;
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

      if(key == "NEXT_OPP_ID")          nextOppId = StringToInteger(val);
      else if(key == "NEXT_TRADE_ID")   nextTradeId = StringToInteger(val);
      else if(key == "LAST_BAR_TIME")   outLastEvaluatedBarTime = (datetime)StringToInteger(val);
      else if(key == "CONSEC_LOSSES")   consecLosses = (int)StringToInteger(val);
      else if(key == "IS_STOPPED")      isStopped = (StringToInteger(val) != 0);
      else if(key == "TOTAL_OPPS")      st.totalOpportunities = (int)StringToInteger(val);
      else if(key == "ACCEPTED_OPPS")   st.acceptedOpportunities = (int)StringToInteger(val);
      else if(key == "REJECTED_OPPS")   st.rejectedOpportunities = (int)StringToInteger(val);
      else if(key == "WIN_OPPS")        st.winningOpportunities = (int)StringToInteger(val);
      else if(key == "LOSS_OPPS")       st.losingOpportunities = (int)StringToInteger(val);
      else if(key == "BE_OPPS")         st.breakevenOpportunities = (int)StringToInteger(val);
      else if(key == "CLOSED_TRADES")   st.closedSimulatedPositions = (int)StringToInteger(val);
      else if(key == "GROSS_PL")        st.totalRealizedGrossPL = StringToDouble(val);
      else if(key == "NET_PL")          st.totalRealizedNetPL = StringToDouble(val);
      else if(key == "COMMISSION")      st.totalCommission = StringToDouble(val);
      else if(key == "PEAK_EQUITY")     st.peakEquityPL = StringToDouble(val);
      else if(key == "MAX_DD")          st.maxDrawdownMoney = StringToDouble(val);
      else if(key == "RECONCILED_GROUP_NET_PL") reconciledNet = StringToDouble(val);
      else if(key == "LAST_SIG_DIR")    st.lastSignalDirection = (ENUM_SIGNAL_DIRECTION)StringToInteger(val);
      else if(key == "LAST_SIG_TIME")   st.lastSignalTime = (datetime)StringToInteger(val);
      else if(key == "LAST_REJECT")     st.lastRejectionReason = val;
     }

   FileClose(handle);

   engine.SetNextTradeId(nextTradeId);
   groups.Init(groups.GetMaxConsecutiveLosingGroups(), nextOppId, consecLosses, isStopped);
   perf.SetStats(st);
   perf.SetReconciledGroupNetPL(reconciledNet);

   return true;
  }

#endif // __PERSISTENCE_MANAGER_MQH__
//+------------------------------------------------------------------+
