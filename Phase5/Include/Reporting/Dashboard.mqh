//+------------------------------------------------------------------+
//|                                                    Dashboard.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Multi-EA aware native chart panel (Paper vs Broker + Magic#)   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_DASHBOARD_MQH__
#define __P4_DASHBOARD_MQH__

#include "..\Reporting\PerformanceTracker.mqh"

//+------------------------------------------------------------------+
class CDashboard
  {
private:
   long            m_chartId;
   string          m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   string          m_strategyTitle;
   string          m_experimentId;
   string          m_modeBanner;
   color           m_modeBannerColor;
   long            m_magicNumber;
   string          m_dashPrefix;
   string          m_markerPrefix;
   int             m_priceDigits;
   bool            m_enabled;
   bool            m_created;

   void            SetLabel(const string name,
                            const int x,
                            const int y,
                            const string text,
                            const color clr,
                            const int fontSize = 9,
                            const bool bold = false);

public:
                   CDashboard(void);

   void            Init(const long chartId,
                        const string symbol,
                        const ENUM_TIMEFRAMES timeframe,
                        const string strategyTitle,
                        const string experimentId,
                        const ENUM_EXECUTION_MODE executionMode,
                        const long accountTradeMode,
                        const long magicNumber,
                        const bool enableUI);

   void            DestroyPanel(void);
   void            DestroyAllMarkers(void);

   void            Update(const string eaStatusText,
                          const color statusColor,
                          const string primaryMetricLabel,
                          const string primaryMetricValue,
                          const SPerformanceStats &stats,
                          const int openPositions,
                          const int pendingGroups,
                          const int consecutiveLosses,
                          const int maxConsecutiveLosses,
                          const double floatingPL);

   void            UpdatePhase5(const string eaStatusText,
                                const color statusColor,
                                const string primaryMetricLabel,
                                const string primaryMetricValue,
                                const SPerformanceStats &stats,
                                const SExecutionSummary &execStats,
                                const int openPositions,
                                const int pendingGroups,
                                const int consecutiveLosses,
                                const int maxConsecutiveLosses,
                                const double floatingPL,
                                const string recoveryStateText);

   void            DrawSignalMarker(const long opportunityId,
                                    const ENUM_SIGNAL_DIRECTION direction,
                                    const datetime barTime,
                                    const double candleLow,
                                    const double candleHigh,
                                    const double stopLoss,
                                    const double takeProfit,
                                    const bool accepted,
                                    const string note);
  };

//+------------------------------------------------------------------+
CDashboard::CDashboard(void)
   : m_chartId(0),
     m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_strategyTitle("XAUUSD PHASE 4 EA"),
     m_experimentId("P4"),
     m_modeBanner("PAPER TRADING (NO LIVE ORDERS)"),
     m_modeBannerColor(clrAqua),
     m_magicNumber(0),
     m_dashPrefix("P4_DASH_"),
     m_markerPrefix("P4_SIG_"),
     m_priceDigits(2),
     m_enabled(true),
     m_created(false)
  {
  }

//+------------------------------------------------------------------+
void CDashboard::Init(const long chartId,
                      const string symbol,
                      const ENUM_TIMEFRAMES timeframe,
                      const string strategyTitle,
                      const string experimentId,
                      const ENUM_EXECUTION_MODE executionMode,
                      const long accountTradeMode,
                      const long magicNumber,
                      const bool enableUI)
  {
   m_chartId       = chartId;
   m_symbol        = symbol;
   m_timeframe     = timeframe;
   m_strategyTitle = strategyTitle;
   m_experimentId  = experimentId;
   m_magicNumber   = magicNumber;
   m_dashPrefix    = "P4_" + IntegerToString(magicNumber) + "_DASH_";
   m_markerPrefix  = "P4_" + IntegerToString(magicNumber) + "_SIG_";

   if(executionMode == EXEC_PAPER_TRADING)
     {
      m_modeBanner      = "PAPER TRADING (NO LIVE ORDERS)";
      m_modeBannerColor = clrAqua;
     }
   else if(accountTradeMode == ACCOUNT_TRADE_MODE_DEMO)
     {
      m_modeBanner      = "BROKER ORDERS [DEMO ACCOUNT]";
      m_modeBannerColor = clrGold;
     }
   else if(accountTradeMode == ACCOUNT_TRADE_MODE_REAL)
     {
      m_modeBanner      = "BROKER ORDERS [LIVE REAL ACCOUNT]";
      m_modeBannerColor = clrOrangeRed;
     }
   else
     {
      m_modeBanner      = "BROKER ORDERS [RESTRICTED]";
      m_modeBannerColor = clrTomato;
     }

   m_priceDigits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(m_priceDigits <= 0) m_priceDigits = 2;

   m_enabled = enableUI;
   m_created = false;
   if(!m_enabled)
      return;

   DestroyPanel();

   string bgName = m_dashPrefix + "BG";
   if(ObjectCreate(m_chartId, bgName, OBJ_RECTANGLE_LABEL, 0, 0, 0))
     {
      ObjectSetInteger(m_chartId, bgName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_XSIZE, 510);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_YSIZE, 412);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BGCOLOR, C'18,22,30');
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_COLOR, C'65,80,105');
      ObjectSetInteger(m_chartId, bgName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BACK, false);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_HIDDEN, true);
      m_created = true;
     }
  }

//+------------------------------------------------------------------+
void CDashboard::DestroyPanel(void)
  {
   if(m_enabled)
      ObjectsDeleteAll(m_chartId, m_dashPrefix);
   m_created = false;
  }

//+------------------------------------------------------------------+
void CDashboard::DestroyAllMarkers(void)
  {
   if(m_enabled)
      ObjectsDeleteAll(m_chartId, m_markerPrefix);
  }

//+------------------------------------------------------------------+
void CDashboard::SetLabel(const string name,
                          const int x,
                          const int y,
                          const string text,
                          const color clr,
                          const int fontSize,
                          const bool bold)
  {
   string objName = m_dashPrefix + name;
   if(ObjectFind(m_chartId, objName) < 0)
     {
      ObjectCreate(m_chartId, objName, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(m_chartId, objName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chartId, objName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chartId, objName, OBJPROP_HIDDEN, true);
     }

   ObjectSetInteger(m_chartId, objName, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(m_chartId, objName, OBJPROP_YDISTANCE, y);
   ObjectSetString(m_chartId, objName, OBJPROP_FONT, bold ? "Consolas Bold" : "Consolas");
   ObjectSetInteger(m_chartId, objName, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(m_chartId, objName, OBJPROP_COLOR, clr);
   ObjectSetString(m_chartId, objName, OBJPROP_TEXT, text);
  }

//+------------------------------------------------------------------+
void CDashboard::Update(const string eaStatusText,
                        const color statusColor,
                        const string primaryMetricLabel,
                        const string primaryMetricValue,
                        const SPerformanceStats &stats,
                        const int openPositions,
                        const int pendingGroups,
                        const int consecutiveLosses,
                        const int maxConsecutiveLosses,
                        const double floatingPL)
  {
   SExecutionSummary emptyExec;
   ZeroMemory(emptyExec);
   UpdatePhase5(eaStatusText, statusColor, primaryMetricLabel, primaryMetricValue,
                stats, emptyExec, openPositions, pendingGroups,
                consecutiveLosses, maxConsecutiveLosses, floatingPL, "OK");
  }

//+------------------------------------------------------------------+
void CDashboard::UpdatePhase5(const string eaStatusText,
                              const color statusColor,
                              const string primaryMetricLabel,
                              const string primaryMetricValue,
                              const SPerformanceStats &stats,
                              const SExecutionSummary &execStats,
                              const int openPositions,
                              const int pendingGroups,
                              const int consecutiveLosses,
                              const int maxConsecutiveLosses,
                              const double floatingPL,
                              const string recoveryStateText)
  {
   if(!m_enabled || !m_created)
      return;

   string acctCurr = AccountInfoString(ACCOUNT_CURRENCY);
   if(acctCurr == "") acctCurr = "USD";

   string tfStr = EnumToString(m_timeframe);
   StringReplace(tfStr, "PERIOD_", "");

   string lastSigTimeStr = (stats.lastSignalTime > 0)
                           ? TimeToString(stats.lastSignalTime, TIME_DATE | TIME_MINUTES)
                           : "None";

   string rejectDisplay = stats.lastRejectionReason;
   if(StringLen(rejectDisplay) > 42)
      rejectDisplay = StringSubstr(rejectDisplay, 0, 39) + "...";

   color netColor = (stats.totalRealizedNetPL > 0.0) ? clrLimeGreen :
                    (stats.totalRealizedNetPL < 0.0 ? clrTomato : clrSilver);
   color lossColor = (consecutiveLosses >= maxConsecutiveLosses) ? clrTomato :
                     (consecutiveLosses > 0 ? clrGold : clrSilver);

   double bal    = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq     = AccountInfoDouble(ACCOUNT_EQUITY);
   double freeM  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double usedM  = AccountInfoDouble(ACCOUNT_MARGIN);

   int x = 24;
   int y = 32;
   int step = 18;

   SetLabel("TITLE",   x, y,             m_strategyTitle + " [" + m_experimentId + "]", clrWhite, 10, true);
   SetLabel("MODE",    x, y + step * 1,  "Mode:          " + m_modeBanner, m_modeBannerColor);
   SetLabel("STATUS",  x, y + step * 2,  "EA Status:     " + eaStatusText + " | Rec:" + recoveryStateText, statusColor);
   SetLabel("SYMBOL",  x, y + step * 3,  "Symbol/TF/Mag: " + m_symbol + " / " + tfStr + " / #" + IntegerToString(m_magicNumber), clrSilver);
   SetLabel("ACCT",    x, y + step * 4,  "Acct B/E/FM:   " + DoubleToString(bal, 0) + " / " + DoubleToString(eq, 0) +
                                         " / " + DoubleToString(freeM, 0) + " (Used:" + DoubleToString(usedM, 0) + ")", clrSilver);
   SetLabel("METRIC",  x, y + step * 5,  primaryMetricLabel + " " + primaryMetricValue, clrGold);
   SetLabel("LASTDIR", x, y + step * 6,  "Last Signal:   " + SignalDirectionToString(stats.lastSignalDirection) +
                                         " (" + lastSigTimeStr + ")", clrWhite);
   SetLabel("TOTOPP",  x, y + step * 7,  "Opportunities: " + IntegerToString(stats.totalOpportunities) +
                                         " (Acc:" + IntegerToString(stats.acceptedOpportunities) +
                                         " Rej:" + IntegerToString(stats.rejectedOpportunities) + ")", clrWhite);
   SetLabel("WINOPP",  x, y + step * 8,  "Winning Opps:  " + IntegerToString(stats.winningOpportunities) +
                                         " | Loss:" + IntegerToString(stats.losingOpportunities) +
                                         " | BE:" + IntegerToString(stats.breakevenOpportunities), clrLimeGreen);
   SetLabel("OPENPOS", x, y + step * 9,  "Positions:     Open " + IntegerToString(openPositions) +
                                         " (Grp:" + IntegerToString(pendingGroups) + ") | Closed " +
                                         IntegerToString(stats.closedSimulatedPositions), clrWhite);
   SetLabel("STREAK",  x, y + step * 10, "Loss Streak:   " + IntegerToString(consecutiveLosses) +
                                         " / " + IntegerToString(maxConsecutiveLosses), lossColor);
   SetLabel("NETPL",   x, y + step * 11, "Net P/L:       " + DoubleToString(stats.totalRealizedNetPL, 2) +
                                         " " + acctCurr + " (Float:" + DoubleToString(floatingPL, 2) + ")", netColor);
   SetLabel("MAXDD",   x, y + step * 12, "Max DD (Flt):  " + DoubleToString(stats.maxDrawdownMoney, 2) + " " + acctCurr +
                                         " | Cls:" + DoubleToString(stats.maxClosedDrawdownMoney, 2), clrOrange);
   SetLabel("EXECQ",   x, y + step * 13, "Exec Fill/Rej: " + IntegerToString(execStats.filledOrders) + "/" +
                                         IntegerToString(execStats.rejectedOrders) + " | Slip(Avg/P95):" +
                                         DoubleToString(execStats.avgAbsSlippagePts, 1) + "/" +
                                         DoubleToString(execStats.p95AbsSlippagePts, 1) + "pts", clrAqua);
   SetLabel("EXECL",   x, y + step * 14, "Latency / Mod: " + DoubleToString(execStats.avgLatencyMs, 2) + "ms | ExtMod:" +
                                         IntegerToString(execStats.externalStopModCount) + " | PartCls:" +
                                         IntegerToString(execStats.partialCloseCount), clrSilver);
   SetLabel("REJECT",  x, y + step * 15, "Last Reject:   " + rejectDisplay, clrLightSalmon);

   ChartRedraw(m_chartId);
  }

//+------------------------------------------------------------------+
void CDashboard::DrawSignalMarker(const long opportunityId,
                                  const ENUM_SIGNAL_DIRECTION direction,
                                  const datetime barTime,
                                  const double candleLow,
                                  const double candleHigh,
                                  const double stopLoss,
                                  const double takeProfit,
                                  const bool accepted,
                                  const string note)
  {
   if(!m_enabled || barTime <= 0 || (direction != SIGNAL_BUY && direction != SIGNAL_SELL))
      return;

   double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   if(point <= 0.0) point = 0.01;

   double offset = 25.0 * point;
   double price  = (direction == SIGNAL_BUY) ? (candleLow - offset) : (candleHigh + offset);

   string name = m_markerPrefix + IntegerToString(opportunityId) + "_" + SignalDirectionToString(direction);
   if(ObjectFind(m_chartId, name) >= 0)
      ObjectDelete(m_chartId, name);

   if(!ObjectCreate(m_chartId, name, OBJ_ARROW, 0, barTime, price))
      return;

   color markerClr = accepted
                     ? ((direction == SIGNAL_BUY) ? clrLimeGreen : clrTomato)
                     : clrOrange;

   ObjectSetInteger(m_chartId, name, OBJPROP_ARROWCODE, (direction == SIGNAL_BUY) ? 233 : 234);
   ObjectSetInteger(m_chartId, name, OBJPROP_ANCHOR, (direction == SIGNAL_BUY) ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(m_chartId, name, OBJPROP_COLOR, markerClr);
   ObjectSetInteger(m_chartId, name, OBJPROP_WIDTH, accepted ? 2 : 1);
   ObjectSetInteger(m_chartId, name, OBJPROP_SELECTABLE, false);

   string tip = "Opp #" + IntegerToString(opportunityId) + " " + SignalDirectionToString(direction) +
                (accepted ? " [ACCEPTED]" : " [REJECTED: " + note + "]");
   if(accepted)
     {
      tip += " | SL=" + DoubleToString(stopLoss, m_priceDigits) +
             " TP1=" + DoubleToString(takeProfit, m_priceDigits);
     }
   ObjectSetString(m_chartId, name, OBJPROP_TOOLTIP, tip);
  }

#endif // __P4_DASHBOARD_MQH__
//+------------------------------------------------------------------+
