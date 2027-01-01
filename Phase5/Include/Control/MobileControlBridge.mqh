//+------------------------------------------------------------------+
//|                                          MobileControlBridge.mqh |
//|                     XAUUSD Multi-EA Architecture - Phase 5B      |
//|   Zero-DLL Atomic JSON Bridge for Mobile + Desktop Remote UI     |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5B"
#property strict

#ifndef __P5_MOBILE_CONTROL_BRIDGE_MQH__
#define __P5_MOBILE_CONTROL_BRIDGE_MQH__

//+------------------------------------------------------------------+
struct SRemoteControlCommand
  {
   long     commandSeq;
   bool     enableTrading;
   int      profileOrPreset;
   int      experimentPreset;
   double   lotSize;
   bool     useCustomRR;
   double   riskRewardRatio;
   bool     resetLossStop;
   bool     emergencyCloseAll;
   string   sourceClient;
   string   updatedAtIso;
  };

//+------------------------------------------------------------------+
struct SRemoteControlStatus
  {
   string   eaName;
   string   eaKey;
   long     magicNumber;
   string   symbol;
   string   timeframe;
   string   executionMode;
   bool     demoOnlyLocked;
   bool     allowRealLocked;
   bool     enableTrading;
   string   eaStatusText;
   int      activeProfile;
   string   activeProfileLabel;
   int      experimentPreset;
   double   lotSize;
   bool     useCustomRR;
   double   effectiveRR;
   double   minAllowedLot;
   double   maxAllowedLot;
   double   accountBalance;
   double   accountEquity;
   double   freeMargin;
   double   floatingPL;
   double   realizedNetPL;
   double   maxDrawdownMoney;
   int      openPositions;
   int      pendingGroups;
   int      winningOpps;
   int      losingOpps;
   int      lossStreak;
   int      maxLossStreak;
   bool     stoppedByLossLimit;
   string   lastRejectReason;
   long     lastAppliedCommandSeq;
   string   lastCommandResult;
   string   serverTimeStr;
   double   currentBid;
   double   currentAsk;
   double   spreadPoints;
  };

//+------------------------------------------------------------------+
void ResetRemoteControlCommand(SRemoteControlCommand &cmd)
  {
   cmd.commandSeq       = 0;
   cmd.enableTrading    = true;
   cmd.profileOrPreset  = 0;
   cmd.experimentPreset = 1;
   cmd.lotSize          = 0.01;
   cmd.useCustomRR      = false;
   cmd.riskRewardRatio  = 1.0;
   cmd.resetLossStop    = false;
   cmd.emergencyCloseAll = false;
   cmd.sourceClient     = "";
   cmd.updatedAtIso     = "";
  }

//+------------------------------------------------------------------+
class CMobileControlBridge
  {
private:
   string   m_symbol;
   long     m_magicNumber;
   string   m_eaKey;
   string   m_controlFile;
   string   m_statusFile;
   double   m_minAllowedLot;
   double   m_maxAllowedLot;
   double   m_minAllowedRR;
   double   m_maxAllowedRR;
   int      m_maxProfileIndex;
   int      m_maxExpPresetIndex;
   long     m_lastAppliedCommandSeq;
   string   m_lastCommandResult;

   string   EscapeJson(const string raw) const;
   bool     ExtractJsonRawToken(const string json, const string key, string &outToken) const;
   string   JsonGetString(const string json, const string key, const string defVal) const;
   long     JsonGetLong(const string json, const string key, const long defVal) const;
   double   JsonGetDouble(const string json, const string key, const double defVal) const;
   bool     JsonGetBool(const string json, const string key, const bool defVal) const;
   double   NormalizeClampedLot(const double requestedLot, string &outNote) const;

public:
            CMobileControlBridge(void);

   void     Init(const string symbol,
                 const long magicNumber,
                 const string eaKey,
                 const double minAllowedLot,
                 const double maxAllowedLot,
                 const int maxProfileIndex = 4,
                 const int maxExpPresetIndex = 12,
                 const double minAllowedRR = 0.25,
                 const double maxAllowedRR = 5.00,
                 const string rootSubFolder = "XAUUSD_Phase5\\Control");

   long     GetLastAppliedCommandSeq(void) const { return m_lastAppliedCommandSeq; }
   void     SetLastAppliedCommandSeq(const long seq) { m_lastAppliedCommandSeq = MathMax(0, seq); }
   string   GetLastCommandResult(void) const { return m_lastCommandResult; }
   string   GetControlFilePath(void) const { return m_controlFile; }
   string   GetStatusFilePath(void) const { return m_statusFile; }

   bool     ParseControlJson(const string jsonText, SRemoteControlCommand &outCmd, string &outClampNotes) const;
   bool     PollCommand(SRemoteControlCommand &outCmd, bool &outHasNewCommand, string &outClampNotes);
   void     AcknowledgeCommand(const long commandSeq, const string resultMsg);
   bool     PublishStatus(const SRemoteControlStatus &st) const;
  };

//+------------------------------------------------------------------+
CMobileControlBridge::CMobileControlBridge(void)
   : m_symbol("XAUUSD"),
     m_magicNumber(0),
     m_eaKey("ea"),
     m_controlFile(""),
     m_statusFile(""),
     m_minAllowedLot(0.01),
     m_maxAllowedLot(0.10),
     m_minAllowedRR(0.25),
     m_maxAllowedRR(5.00),
     m_maxProfileIndex(4),
     m_maxExpPresetIndex(12),
     m_lastAppliedCommandSeq(0),
     m_lastCommandResult("Initialized")
  {
  }

//+------------------------------------------------------------------+
void CMobileControlBridge::Init(const string symbol,
                                const long magicNumber,
                                const string eaKey,
                                const double minAllowedLot,
                                const double maxAllowedLot,
                                const int maxProfileIndex,
                                const int maxExpPresetIndex,
                                const double minAllowedRR,
                                const double maxAllowedRR,
                                const string rootSubFolder)
  {
   m_symbol            = symbol;
   m_magicNumber       = magicNumber;
   m_eaKey             = eaKey;
   m_minAllowedLot     = MathMax(0.01, minAllowedLot);
   m_maxAllowedLot     = MathMax(m_minAllowedLot, maxAllowedLot);
   m_maxProfileIndex   = MathMax(0, maxProfileIndex);
   m_maxExpPresetIndex = MathMax(0, maxExpPresetIndex);
   m_minAllowedRR      = MathMax(0.10, minAllowedRR);
   m_maxAllowedRR      = MathMax(m_minAllowedRR, maxAllowedRR);

   FolderCreate("XAUUSD_Phase5");
   FolderCreate(rootSubFolder);

   string magTag = "M" + IntegerToString(magicNumber);
   m_controlFile = rootSubFolder + "\\control_" + magTag + ".json";
   m_statusFile  = rootSubFolder + "\\status_" + magTag + ".json";
  }

//+------------------------------------------------------------------+
string CMobileControlBridge::EscapeJson(const string raw) const
  {
   string s = raw;
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", " ");
   StringReplace(s, "\n", " ");
   StringReplace(s, "\t", " ");
   return s;
  }

//+------------------------------------------------------------------+
bool CMobileControlBridge::ExtractJsonRawToken(const string json, const string key, string &outToken) const
  {
   outToken = "";
   string needle = "\"" + key + "\"";
   int kPos = StringFind(json, needle);
   if(kPos < 0) return false;

   int cPos = StringFind(json, ":", kPos + StringLen(needle));
   if(cPos < 0) return false;

   int len = StringLen(json);
   int p = cPos + 1;
   while(p < len)
     {
      ushort ch = StringGetCharacter(json, p);
      if(ch != ' ' && ch != '\t' && ch != '\r' && ch != '\n')
         break;
      p++;
     }
   if(p >= len) return false;

   ushort firstCh = StringGetCharacter(json, p);
   if(firstCh == '"')
     {
      int start = p + 1;
      int end   = start;
      while(end < len)
        {
         ushort c = StringGetCharacter(json, end);
         if(c == '"' && (end == start || StringGetCharacter(json, end - 1) != '\\'))
            break;
         end++;
        }
      outToken = StringSubstr(json, start, end - start);
      return true;
     }

   int end = p;
   while(end < len)
     {
      ushort c = StringGetCharacter(json, end);
      if(c == ',' || c == '}' || c == ']' || c == ' ' || c == '\t' || c == '\r' || c == '\n')
         break;
      end++;
     }
   outToken = StringSubstr(json, p, end - p);
   return (StringLen(outToken) > 0);
  }

//+------------------------------------------------------------------+
string CMobileControlBridge::JsonGetString(const string json, const string key, const string defVal) const
  {
   string tok = "";
   if(!ExtractJsonRawToken(json, key, tok)) return defVal;
   return tok;
  }

//+------------------------------------------------------------------+
long CMobileControlBridge::JsonGetLong(const string json, const string key, const long defVal) const
  {
   string tok = "";
   if(!ExtractJsonRawToken(json, key, tok)) return defVal;
   return StringToInteger(tok);
  }

//+------------------------------------------------------------------+
double CMobileControlBridge::JsonGetDouble(const string json, const string key, const double defVal) const
  {
   string tok = "";
   if(!ExtractJsonRawToken(json, key, tok)) return defVal;
   return StringToDouble(tok);
  }

//+------------------------------------------------------------------+
bool CMobileControlBridge::JsonGetBool(const string json, const string key, const bool defVal) const
  {
   string tok = "";
   if(!ExtractJsonRawToken(json, key, tok)) return defVal;
   StringToLower(tok);
   if(tok == "true" || tok == "1") return true;
   if(tok == "false" || tok == "0") return false;
   return defVal;
  }

//+------------------------------------------------------------------+
double CMobileControlBridge::NormalizeClampedLot(const double requestedLot, string &outNote) const
  {
   outNote = "";
   double lot = requestedLot;
   if(!MathIsValidNumber(lot) || lot <= 0.0)
     {
      outNote = "Invalid lot reset to min";
      lot = m_minAllowedLot;
     }
   if(lot < m_minAllowedLot)
     {
      outNote = "Lot clamped up to RemoteMinLot(" + DoubleToString(m_minAllowedLot, 2) + ")";
      lot = m_minAllowedLot;
     }
   if(lot > m_maxAllowedLot)
     {
      outNote = "Lot clamped down to RemoteMaxLot(" + DoubleToString(m_maxAllowedLot, 2) + ")";
      lot = m_maxAllowedLot;
     }

   double vMin  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
   double vMax  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
   double vStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
   if(vMin > 0.0 && lot < vMin) lot = vMin;
   if(vMax > 0.0 && lot > vMax) lot = vMax;
   if(vStep > 0.0)
     {
      double base = (vMin > 0.0) ? vMin : 0.0;
      double steps = MathRound((lot - base) / vStep);
      lot = NormalizeDouble(base + steps * vStep, 2);
     }
   return MathMax(m_minAllowedLot, MathMin(m_maxAllowedLot, lot));
  }

//+------------------------------------------------------------------+
bool CMobileControlBridge::ParseControlJson(const string jsonText,
                                            SRemoteControlCommand &outCmd,
                                            string &outClampNotes) const
  {
   ResetRemoteControlCommand(outCmd);
   outClampNotes = "";
   if(StringLen(jsonText) < 2)
      return false;

   outCmd.commandSeq        = JsonGetLong(jsonText, "commandSeq", 0);
   if(outCmd.commandSeq <= 0)
      return false;

   outCmd.enableTrading     = JsonGetBool(jsonText, "enableTrading", true);
   int rawProf              = (int)JsonGetLong(jsonText, "profileOrPreset", 0);
   outCmd.profileOrPreset   = MathMax(0, MathMin(m_maxProfileIndex, rawProf));
   if(outCmd.profileOrPreset != rawProf)
      outClampNotes += "Profile clamped; ";

   int rawExp               = (int)JsonGetLong(jsonText, "experimentPreset", 1);
   outCmd.experimentPreset  = MathMax(0, MathMin(m_maxExpPresetIndex, rawExp));

   string lotNote = "";
   outCmd.lotSize           = NormalizeClampedLot(JsonGetDouble(jsonText, "lotSize", m_minAllowedLot), lotNote);
   if(lotNote != "")
      outClampNotes += lotNote + "; ";

   outCmd.useCustomRR       = JsonGetBool(jsonText, "useCustomRR", false);
   double rawRR             = JsonGetDouble(jsonText, "riskRewardRatio", 1.0);
   outCmd.riskRewardRatio   = MathMax(m_minAllowedRR, MathMin(m_maxAllowedRR, rawRR));
   if(MathAbs(outCmd.riskRewardRatio - rawRR) > 1e-6)
      outClampNotes += "RR clamped; ";

   outCmd.resetLossStop     = JsonGetBool(jsonText, "resetLossStop", false);
   outCmd.emergencyCloseAll = JsonGetBool(jsonText, "emergencyCloseAll", false);
   outCmd.sourceClient      = JsonGetString(jsonText, "sourceClient", "RemoteUI");
   outCmd.updatedAtIso      = JsonGetString(jsonText, "updatedAtIso", "");
   return true;
  }

//+------------------------------------------------------------------+
bool CMobileControlBridge::PollCommand(SRemoteControlCommand &outCmd,
                                         bool &outHasNewCommand,
                                         string &outClampNotes)
  {
   outHasNewCommand = false;
   outClampNotes    = "";
   ResetRemoteControlCommand(outCmd);

   if(!FileIsExist(m_controlFile))
      return true;

   int h = FileOpen(m_controlFile, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE)
      return false;

   string content = "";
   while(!FileIsEnding(h))
      content += FileReadString(h) + "\n";
   FileClose(h);

   SRemoteControlCommand parsed;
   if(!ParseControlJson(content, parsed, outClampNotes))
      return false;

   if(parsed.commandSeq <= m_lastAppliedCommandSeq)
      return true;

   outCmd           = parsed;
   outHasNewCommand = true;
   return true;
  }

//+------------------------------------------------------------------+
void CMobileControlBridge::AcknowledgeCommand(const long commandSeq, const string resultMsg)
  {
   if(commandSeq > m_lastAppliedCommandSeq)
      m_lastAppliedCommandSeq = commandSeq;
   m_lastCommandResult = resultMsg;
  }

//+------------------------------------------------------------------+
bool CMobileControlBridge::PublishStatus(const SRemoteControlStatus &st) const
  {
   int h = FileOpen(m_statusFile, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE)
      return false;

   string json = "{\r\n" +
      "  \"eaName\": \"" + EscapeJson(st.eaName) + "\",\r\n" +
      "  \"eaKey\": \"" + EscapeJson(st.eaKey) + "\",\r\n" +
      "  \"magicNumber\": " + IntegerToString(st.magicNumber) + ",\r\n" +
      "  \"symbol\": \"" + EscapeJson(st.symbol) + "\",\r\n" +
      "  \"timeframe\": \"" + EscapeJson(st.timeframe) + "\",\r\n" +
      "  \"executionMode\": \"" + EscapeJson(st.executionMode) + "\",\r\n" +
      "  \"demoOnlyLocked\": " + (st.demoOnlyLocked ? "true" : "false") + ",\r\n" +
      "  \"allowRealLocked\": " + (st.allowRealLocked ? "true" : "false") + ",\r\n" +
      "  \"enableTrading\": " + (st.enableTrading ? "true" : "false") + ",\r\n" +
      "  \"eaStatusText\": \"" + EscapeJson(st.eaStatusText) + "\",\r\n" +
      "  \"activeProfile\": " + IntegerToString(st.activeProfile) + ",\r\n" +
      "  \"activeProfileLabel\": \"" + EscapeJson(st.activeProfileLabel) + "\",\r\n" +
      "  \"experimentPreset\": " + IntegerToString(st.experimentPreset) + ",\r\n" +
      "  \"lotSize\": " + DoubleToString(st.lotSize, 2) + ",\r\n" +
      "  \"useCustomRR\": " + (st.useCustomRR ? "true" : "false") + ",\r\n" +
      "  \"effectiveRR\": " + DoubleToString(st.effectiveRR, 2) + ",\r\n" +
      "  \"minAllowedLot\": " + DoubleToString(st.minAllowedLot, 2) + ",\r\n" +
      "  \"maxAllowedLot\": " + DoubleToString(st.maxAllowedLot, 2) + ",\r\n" +
      "  \"accountBalance\": " + DoubleToString(st.accountBalance, 2) + ",\r\n" +
      "  \"accountEquity\": " + DoubleToString(st.accountEquity, 2) + ",\r\n" +
      "  \"freeMargin\": " + DoubleToString(st.freeMargin, 2) + ",\r\n" +
      "  \"floatingPL\": " + DoubleToString(st.floatingPL, 2) + ",\r\n" +
      "  \"realizedNetPL\": " + DoubleToString(st.realizedNetPL, 2) + ",\r\n" +
      "  \"maxDrawdownMoney\": " + DoubleToString(st.maxDrawdownMoney, 2) + ",\r\n" +
      "  \"openPositions\": " + IntegerToString(st.openPositions) + ",\r\n" +
      "  \"pendingGroups\": " + IntegerToString(st.pendingGroups) + ",\r\n" +
      "  \"winningOpps\": " + IntegerToString(st.winningOpps) + ",\r\n" +
      "  \"losingOpps\": " + IntegerToString(st.losingOpps) + ",\r\n" +
      "  \"lossStreak\": " + IntegerToString(st.lossStreak) + ",\r\n" +
      "  \"maxLossStreak\": " + IntegerToString(st.maxLossStreak) + ",\r\n" +
      "  \"stoppedByLossLimit\": " + (st.stoppedByLossLimit ? "true" : "false") + ",\r\n" +
      "  \"lastRejectReason\": \"" + EscapeJson(st.lastRejectReason) + "\",\r\n" +
      "  \"lastAppliedCommandSeq\": " + IntegerToString(m_lastAppliedCommandSeq) + ",\r\n" +
      "  \"lastCommandResult\": \"" + EscapeJson(m_lastCommandResult) + "\",\r\n" +
      "  \"serverTimeStr\": \"" + EscapeJson(st.serverTimeStr) + "\",\r\n" +
      "  \"currentBid\": " + DoubleToString(st.currentBid, 2) + ",\r\n" +
      "  \"currentAsk\": " + DoubleToString(st.currentAsk, 2) + ",\r\n" +
      "  \"spreadPoints\": " + DoubleToString(st.spreadPoints, 1) + "\r\n" +
      "}\r\n";

   FileWriteString(h, json);
   FileClose(h);
   return true;
  }

#endif // __P5_MOBILE_CONTROL_BRIDGE_MQH__
//+------------------------------------------------------------------+
