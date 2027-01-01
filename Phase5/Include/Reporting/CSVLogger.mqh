//+------------------------------------------------------------------+
//|                                                    CSVLogger.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Per-strategy CSV audit logs supporting Paper & Broker modes    |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_CSV_LOGGER_MQH__
#define __P4_CSV_LOGGER_MQH__

#include "..\Trading\TradeGroupManager.mqh"

//+------------------------------------------------------------------+
class CCSVLogger
  {
private:
   string   m_folder;
   string   m_experimentId;
   string   m_oppFile;
   string   m_tradesFile;
   string   m_eventsFile;
   string   m_execFile;
   int      m_priceDigits;
   bool     m_keepOpenInTester;

   int      m_oppHandle;
   int      m_tradesHandle;
   int      m_eventsHandle;
   int      m_execHandle;

   string   SanitizePathToken(const string raw) const;
   string   EscapeCsv(const string raw) const;
   string   FormatTime(const datetime dt) const;
   string   JoinDoubles(const double &arr[], const int count, const int digits) const;
   string   JoinPositionIds(const ulong &arr[], const int count) const;
   bool     OpenOrInitCsv(const string filePath, const string headerLine, int &persistentHandle);
   void     WriteRow(const string filePath, int &persistentHandle, const string row);

public:
            CCSVLogger(void);
           ~CCSVLogger(void);

   bool     Init(const string strategyTag,
                 const string symbol,
                 const ENUM_TIMEFRAMES timeframe,
                 const long magicNumber,
                 const string experimentId,
                 const bool isTester,
                 const string baseFolder = "XAUUSD_Phase5");

   void     CloseAll(void);
   void     FlushAll(void);

   string   GetFolder(void) const { return m_folder; }

   bool     LogOpportunity(const SOpportunityGroup &grp);
   bool     LogClosedTrade(const SManagedTrade &trade);
   bool     LogEvent(const string eventType, const long opportunityId, const string details);
   bool     LogExecutionQuality(const long magicNumber,
                                const long groupId,
                                const ENUM_SIGNAL_DIRECTION direction,
                                const datetime signalTime,
                                const datetime submitTime,
                                const SExecutionTradeFill &fill);
  };

//+------------------------------------------------------------------+
CCSVLogger::CCSVLogger(void)
   : m_folder(""),
     m_experimentId("P5"),
     m_oppFile(""),
     m_tradesFile(""),
     m_eventsFile(""),
     m_execFile(""),
     m_priceDigits(2),
     m_keepOpenInTester(false),
     m_oppHandle(INVALID_HANDLE),
     m_tradesHandle(INVALID_HANDLE),
     m_eventsHandle(INVALID_HANDLE),
     m_execHandle(INVALID_HANDLE)
  {
  }

//+------------------------------------------------------------------+
CCSVLogger::~CCSVLogger(void)
  {
   CloseAll();
  }

//+------------------------------------------------------------------+
string CCSVLogger::SanitizePathToken(const string raw) const
  {
   string out = raw;
   string bad[] = {"\\", "/", ":", "*", "?", "\"", "<", ">", "|", " "};
   for(int i = 0; i < ArraySize(bad); i++)
      StringReplace(out, bad[i], "_");
   return out;
  }

//+------------------------------------------------------------------+
string CCSVLogger::EscapeCsv(const string raw) const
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
string CCSVLogger::FormatTime(const datetime dt) const
  {
   if(dt <= 0) return "";
   return TimeToString(dt, TIME_DATE | TIME_MINUTES | TIME_SECONDS);
  }

//+------------------------------------------------------------------+
string CCSVLogger::JoinDoubles(const double &arr[], const int count, const int digits) const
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
string CCSVLogger::JoinPositionIds(const ulong &arr[], const int count) const
  {
   string s = "";
   for(int i = 0; i < count; i++)
     {
      if(i > 0) s += ";";
      s += IntegerToString((long)arr[i]);
     }
   return s;
  }

//+------------------------------------------------------------------+
bool CCSVLogger::OpenOrInitCsv(const string filePath, const string headerLine, int &persistentHandle)
  {
   int h = FileOpen(filePath, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE)
     {
      Print("[Phase4][CSVLogger] Failed to open ", filePath, " Error=", GetLastError());
      return false;
     }

   if(FileSize(h) == 0)
      FileWriteString(h, headerLine + "\r\n");

   if(m_keepOpenInTester)
     {
      FileSeek(h, 0, SEEK_END);
      persistentHandle = h;
     }
   else
     {
      FileClose(h);
      persistentHandle = INVALID_HANDLE;
     }

   return true;
  }

//+------------------------------------------------------------------+
void CCSVLogger::WriteRow(const string filePath, int &persistentHandle, const string row)
  {
   if(m_keepOpenInTester && persistentHandle != INVALID_HANDLE)
     {
      FileWriteString(persistentHandle, row + "\r\n");
      return;
     }

   int h = FileOpen(filePath, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE)
      return;
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, row + "\r\n");
   FileClose(h);
  }

//+------------------------------------------------------------------+
void CCSVLogger::FlushAll(void)
  {
   if(m_oppHandle != INVALID_HANDLE)    FileFlush(m_oppHandle);
   if(m_tradesHandle != INVALID_HANDLE) FileFlush(m_tradesHandle);
   if(m_eventsHandle != INVALID_HANDLE) FileFlush(m_eventsHandle);
   if(m_execHandle != INVALID_HANDLE)   FileFlush(m_execHandle);
  }

//+------------------------------------------------------------------+
void CCSVLogger::CloseAll(void)
  {
   if(m_oppHandle != INVALID_HANDLE)
     {
      FileClose(m_oppHandle);
      m_oppHandle = INVALID_HANDLE;
     }
   if(m_tradesHandle != INVALID_HANDLE)
     {
      FileClose(m_tradesHandle);
      m_tradesHandle = INVALID_HANDLE;
     }
   if(m_eventsHandle != INVALID_HANDLE)
     {
      FileClose(m_eventsHandle);
      m_eventsHandle = INVALID_HANDLE;
     }
   if(m_execHandle != INVALID_HANDLE)
     {
      FileClose(m_execHandle);
      m_execHandle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
bool CCSVLogger::Init(const string strategyTag,
                      const string symbol,
                      const ENUM_TIMEFRAMES timeframe,
                      const long magicNumber,
                      const string experimentId,
                      const bool isTester,
                      const string baseFolder)
  {
   CloseAll();
   m_priceDigits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(m_priceDigits <= 0) m_priceDigits = 2;

   m_experimentId     = (experimentId == "") ? "P5-CUSTOM" : experimentId;
   m_keepOpenInTester = isTester;

   string cleanRoot = (baseFolder == "") ? "XAUUSD_Phase5" : baseFolder;
   string stratTok  = SanitizePathToken((strategyTag == "") ? "STRATEGY" : strategyTag);
   string scope     = SanitizePathToken(symbol) + "_" + EnumToString(timeframe) + "_M" + IntegerToString(magicNumber);
   m_folder         = cleanRoot + "\\" + stratTok + "\\" + scope;

   FolderCreate(cleanRoot);
   FolderCreate(cleanRoot + "\\" + stratTok);
   FolderCreate(m_folder);

   m_oppFile    = m_folder + "\\opportunities.csv";
   m_tradesFile = m_folder + "\\trades.csv";
   m_eventsFile = m_folder + "\\events.csv";
   m_execFile   = m_folder + "\\execution_quality.csv";

   bool ok = true;
   ok &= OpenOrInitCsv(m_oppFile,
                       "ExperimentID,ExecutionMode,MagicNumber,OpportunityID,Direction,SignalCandleTime,EntryTime,"
                       "PullbackUsed,PullbackBarsWaited,EMA50_Latest,EMA50_Previous,PrevClose,LatestClose,"
                       "CrossoverHigh,CrossoverLow,CrossoverBody,BodyToRangeRatio,RangeToATRRatio,PrevCandleDir,"
                       "ATR14,ATRRelRatio,EntryToEMA_ATR,EMASlopeN,M15_Close,M15_EMA50,H1_Close,H1_EMA50,"
                       "DynamicBuffer,EntryPrices,StopLoss,TakeProfits,LotSizes,BrokerPositionIDs,"
                       "PlannedGroupRisk,PortfolioOpenRiskAtEntry,ActualGroupGrossPL,ActualGroupCommission,"
                       "ActualGroupSwap,ActualGroupNetPL,GroupCloseTime,ResultClass,ConsecutiveLossCount,RejectionReason",
                       m_oppHandle);

   ok &= OpenOrInitCsv(m_tradesFile,
                       "ExperimentID,ExecutionMode,MagicNumber,TradeID,BrokerPositionID,GroupID,TradeIndex,"
                       "Direction,LotSize,OpenTime,EntryPrice,StopLoss,TakeProfit,EntrySpreadPoints,"
                       "Commission,Swap,CloseTime,ClosePrice,CloseReason,GrossPL,NetPL",
                       m_tradesHandle);

   ok &= OpenOrInitCsv(m_eventsFile,
                       "ExperimentID,Timestamp,EventType,OpportunityID,Details",
                       m_eventsHandle);

   ok &= OpenOrInitCsv(m_execFile,
                       "ExperimentID,MagicNumber,GroupID,TradeIndex,Direction,SignalTime,SubmitTime,"
                       "RequestedLot,FilledLot,RequestedPrice,FillPrice,SpreadPoints,SignedSlippagePoints,"
                       "AbsSlippagePoints,SlippagePriceUnits,SignalToSubmitMs,SubmitToResponseMs,"
                       "TotalLatencyMs,Retcode,RetcodeDesc,PartialFill,RejectReason",
                       m_execHandle);

   return ok;
  }

//+------------------------------------------------------------------+
bool CCSVLogger::LogOpportunity(const SOpportunityGroup &grp)
  {
   int n = grp.expectedTradeCount;
   string entriesStr = (n > 0) ? JoinDoubles(grp.entryPrices, n, m_priceDigits) : "";
   string tpsStr     = (n > 0) ? JoinDoubles(grp.takeProfits, n, m_priceDigits) : "";
   string lotsStr    = (n > 0) ? JoinDoubles(grp.lotSizes, n, 2) : "";
   string posIdsStr  = (n > 0) ? JoinPositionIds(grp.brokerPositionIds, n) : "";

   string row =
      EscapeCsv(m_experimentId) + "," +
      ExecutionModeToString(grp.executionMode) + "," +
      IntegerToString(grp.magicNumber) + "," +
      IntegerToString(grp.opportunityId) + "," +
      SignalDirectionToString(grp.direction) + "," +
      EscapeCsv(FormatTime(grp.signalCandleTime)) + "," +
      EscapeCsv(FormatTime(grp.entryTime)) + "," +
      IntegerToString(grp.pullbackUsed ? 1 : 0) + "," +
      IntegerToString(grp.pullbackBarsWaited) + "," +
      DoubleToString(grp.emaValue, m_priceDigits + 2) + "," +
      DoubleToString(grp.previousEMA, m_priceDigits + 2) + "," +
      DoubleToString(grp.previousClose, m_priceDigits) + "," +
      DoubleToString(grp.latestClose, m_priceDigits) + "," +
      DoubleToString(grp.crossoverHigh, m_priceDigits) + "," +
      DoubleToString(grp.crossoverLow, m_priceDigits) + "," +
      DoubleToString(grp.crossoverBody, m_priceDigits) + "," +
      DoubleToString(grp.bodyToRangeRatio, 4) + "," +
      DoubleToString(grp.rangeToATRRatio, 4) + "," +
      EscapeCsv(grp.prevCandleDir) + "," +
      DoubleToString(grp.atr14, m_priceDigits + 2) + "," +
      DoubleToString(grp.atrRelRatio, 4) + "," +
      DoubleToString(grp.entryToEMA_ATR, 4) + "," +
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
      EscapeCsv(posIdsStr) + "," +
      DoubleToString(grp.plannedGroupRisk, 2) + "," +
      DoubleToString(grp.portfolioOpenRiskAtEntry, 2) + "," +
      DoubleToString(grp.actualGroupGrossPL, 2) + "," +
      DoubleToString(grp.actualGroupCommission, 2) + "," +
      DoubleToString(grp.actualGroupSwap, 2) + "," +
      DoubleToString(grp.actualGroupNetPL, 2) + "," +
      EscapeCsv(FormatTime(grp.closeTime)) + "," +
      GroupResultToString(grp.resultClass) + "," +
      IntegerToString(grp.consecutiveLossCountAfter) + "," +
      EscapeCsv(grp.rejectionReason);

   WriteRow(m_oppFile, m_oppHandle, row);
   return true;
  }

//+------------------------------------------------------------------+
bool CCSVLogger::LogClosedTrade(const SManagedTrade &trade)
  {
   string modeStr = trade.isBrokerOrder ? "BROKER_ORDERS" : "PAPER_TRADING";
   string row =
      EscapeCsv(m_experimentId) + "," +
      modeStr + "," +
      IntegerToString(trade.magicNumber) + "," +
      IntegerToString(trade.tradeId) + "," +
      IntegerToString((long)trade.brokerPositionId) + "," +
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
      DoubleToString(trade.swap, 2) + "," +
      EscapeCsv(FormatTime(trade.closeTime)) + "," +
      DoubleToString(trade.closePrice, m_priceDigits) + "," +
      EscapeCsv(trade.closeReason) + "," +
      DoubleToString(trade.grossPL, 2) + "," +
      DoubleToString(trade.netPL, 2);

   WriteRow(m_tradesFile, m_tradesHandle, row);
   return true;
  }

//+------------------------------------------------------------------+
bool CCSVLogger::LogEvent(const string eventType, const long opportunityId, const string details)
  {
   datetime now = TimeCurrent();
   if(now <= 0) now = TimeLocal();

   string row =
      EscapeCsv(m_experimentId) + "," +
      EscapeCsv(FormatTime(now)) + "," +
      EscapeCsv(eventType) + "," +
      IntegerToString(opportunityId) + "," +
      EscapeCsv(details);

   WriteRow(m_eventsFile, m_eventsHandle, row);
   return true;
  }

//+------------------------------------------------------------------+
bool CCSVLogger::LogExecutionQuality(const long magicNumber,
                                     const long groupId,
                                     const ENUM_SIGNAL_DIRECTION direction,
                                     const datetime signalTime,
                                     const datetime submitTime,
                                     const SExecutionTradeFill &fill)
  {
   string row =
      EscapeCsv(m_experimentId) + "," +
      IntegerToString(magicNumber) + "," +
      IntegerToString(groupId) + "," +
      IntegerToString(fill.tradeIndexInGroup) + "," +
      SignalDirectionToString(direction) + "," +
      EscapeCsv(FormatTime(signalTime)) + "," +
      EscapeCsv(FormatTime(submitTime)) + "," +
      DoubleToString(fill.requestedLot, 2) + "," +
      DoubleToString(fill.filledLot, 2) + "," +
      DoubleToString(fill.requestedPrice, m_priceDigits) + "," +
      DoubleToString(fill.fillPrice, m_priceDigits) + "," +
      DoubleToString(fill.spreadPoints, 1) + "," +
      DoubleToString(fill.signedSlippagePoints, 2) + "," +
      DoubleToString(fill.absSlippagePoints, 2) + "," +
      DoubleToString(fill.slippagePriceUnits, m_priceDigits + 2) + "," +
      DoubleToString(fill.signalToSubmitMs, 3) + "," +
      DoubleToString(fill.submitToResponseMs, 3) + "," +
      DoubleToString(fill.totalLatencyMs, 3) + "," +
      IntegerToString((long)fill.retcode) + "," +
      EscapeCsv(fill.retcodeDesc) + "," +
      IntegerToString(fill.isPartialFill ? 1 : 0) + "," +
      EscapeCsv(fill.errorMessage);

   WriteRow(m_execFile, m_execHandle, row);
   return true;
  }

#endif // __P4_CSV_LOGGER_MQH__
//+------------------------------------------------------------------+
