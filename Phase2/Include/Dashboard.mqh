//+------------------------------------------------------------------+
//|                                                    Dashboard.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|     Native MQL5 chart status panel and crossover signal markers  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __DASHBOARD_MQH__
#define __DASHBOARD_MQH__

#include "PerformanceTracker.mqh"

#define DASH_PREFIX "XAU_EMA50_P2_DASH_"
#define MARKER_PREFIX "XAU_EMA50_P2_SIG_"

//+------------------------------------------------------------------+
//| Class CDashboard                                                 |
//| Renders Phase 2 on-chart paper-trading dashboard & arrows.       |
//+------------------------------------------------------------------+
class CDashboard
  {
private:
   long     m_chartId;
   string   m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   int      m_priceDigits;
   bool     m_created;

   void     SetLabel(const string name,
                     const int x,
                     const int y,
                     const string text,
                     const color clr,
                     const int fontSize = 9,
                     const bool bold = false);

public:
            CDashboard(void);

   void     Init(const long chartId, const string symbol, const ENUM_TIMEFRAMES timeframe);
   void     DestroyPanel(void);
   void     DestroyAllMarkers(void);

   void     Update(const string eaStatusText,
                   const color statusColor,
                   const double latestEMA,
                   const SPerformanceStats &stats,
                   const int openPositions,
                   const int pendingGroups,
                   const int maxConcurrentGroups,
                   const int consecutiveLosses,
                   const int maxConsecutiveLosses,
                   const double floatingPL);

   void     DrawSignalMarker(const long opportunityId,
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
//| Constructor                                                      |
//+------------------------------------------------------------------+
CDashboard::CDashboard(void)
   : m_chartId(0),
     m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_priceDigits(2),
     m_created(false)
  {
  }

//+------------------------------------------------------------------+
//| Initialize dashboard panel                                       |
//+------------------------------------------------------------------+
void CDashboard::Init(const long chartId, const string symbol, const ENUM_TIMEFRAMES timeframe)
  {
   m_chartId     = chartId;
   m_symbol      = symbol;
   m_timeframe   = timeframe;
   m_priceDigits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(m_priceDigits <= 0) m_priceDigits = 2;

   DestroyPanel();

   string bgName = DASH_PREFIX + "BG";
   if(ObjectCreate(m_chartId, bgName, OBJ_RECTANGLE_LABEL, 0, 0, 0))
     {
      ObjectSetInteger(m_chartId, bgName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_XSIZE, 445);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_YSIZE, 336);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BGCOLOR, C'18,22,30');
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_COLOR, C'65,80,105');
      ObjectSetInteger(m_chartId, bgName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_BACK, false);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chartId, bgName, OBJPROP_HIDDEN, true);
     }

   m_created = true;
  }

//+------------------------------------------------------------------+
//| Remove dashboard panel objects                                   |
//+------------------------------------------------------------------+
void CDashboard::DestroyPanel(void)
  {
   ObjectsDeleteAll(m_chartId, DASH_PREFIX);
   m_created = false;
  }

//+------------------------------------------------------------------+
//| Remove signal arrow markers                                      |
//+------------------------------------------------------------------+
void CDashboard::DestroyAllMarkers(void)
  {
   ObjectsDeleteAll(m_chartId, MARKER_PREFIX);
  }

//+------------------------------------------------------------------+
//| Create or update a label inside the panel                        |
//+------------------------------------------------------------------+
void CDashboard::SetLabel(const string name,
                          const int x,
                          const int y,
                          const string text,
                          const color clr,
                          const int fontSize,
                          const bool bold)
  {
   string objName = DASH_PREFIX + name;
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
//| Refresh all dashboard fields                                     |
//+------------------------------------------------------------------+
void CDashboard::Update(const string eaStatusText,
                        const color statusColor,
                        const double latestEMA,
                        const SPerformanceStats &stats,
                        const int openPositions,
                        const int pendingGroups,
                        const int maxConcurrentGroups,
                        const int consecutiveLosses,
                        const int maxConsecutiveLosses,
                        const double floatingPL)
  {
   if(!m_created)
      return;

   string acctCurr = AccountInfoString(ACCOUNT_CURRENCY);
   if(acctCurr == "") acctCurr = "USD";

   string tfStr = EnumToString(m_timeframe);
   StringReplace(tfStr, "PERIOD_", "");

   string emaText = (latestEMA > 0.0) ? DoubleToString(latestEMA, m_priceDigits) : "Waiting...";
   string lastSigTimeStr = (stats.lastSignalTime > 0)
                           ? TimeToString(stats.lastSignalTime, TIME_DATE | TIME_MINUTES)
                           : "None";

   string rejectDisplay = stats.lastRejectionReason;
   if(StringLen(rejectDisplay) > 40)
      rejectDisplay = StringSubstr(rejectDisplay, 0, 37) + "...";

   color netColor = (stats.totalRealizedNetPL > 0.0) ? clrLimeGreen :
                    (stats.totalRealizedNetPL < 0.0 ? clrTomato : clrSilver);
   color lossColor = (consecutiveLosses >= maxConsecutiveLosses) ? clrTomato :
                     (consecutiveLosses > 0 ? clrGold : clrSilver);

   int x = 24;
   int y = 32;
   int step = 18;

   SetLabel("TITLE",   x, y,             "XAUUSD EMA50 PHASE 2 RESEARCH EA", clrWhite, 10, true);
   SetLabel("MODE",    x, y + step * 1,  "Mode:          PAPER (MAX " + IntegerToString(maxConcurrentGroups) + " GROUPS)", clrAqua);
   SetLabel("STATUS",  x, y + step * 2,  "EA Status:     " + eaStatusText, statusColor);
   SetLabel("SYMBOL",  x, y + step * 3,  "Symbol / TF:   " + m_symbol + " / " + tfStr, clrSilver);
   SetLabel("EMA",     x, y + step * 4,  "EMA 50 (Bar1): " + emaText, clrGold);
   SetLabel("LASTDIR", x, y + step * 5,  "Last Signal:   " + SignalDirectionToString(stats.lastSignalDirection), clrWhite);
   SetLabel("LASTTM",  x, y + step * 6,  "Signal Time:   " + lastSigTimeStr, clrSilver);
   SetLabel("TOTOPP",  x, y + step * 7,  "Opportunities: " + IntegerToString(stats.totalOpportunities) +
                                         " (Acc:" + IntegerToString(stats.acceptedOpportunities) +
                                         " Rej:" + IntegerToString(stats.rejectedOpportunities) + ")", clrWhite);
   SetLabel("WINOPP",  x, y + step * 8,  "Winning Opps:  " + IntegerToString(stats.winningOpportunities), clrLimeGreen);
   SetLabel("LOSOPP",  x, y + step * 9,  "Losing Opps:   " + IntegerToString(stats.losingOpportunities) +
                                         " (BE:" + IntegerToString(stats.breakevenOpportunities) + ")", clrTomato);
   SetLabel("OPENPOS", x, y + step * 10, "Open Sim Pos:  " + IntegerToString(openPositions) +
                                         " (Groups:" + IntegerToString(pendingGroups) + ")", clrWhite);
   SetLabel("CLSPOS",  x, y + step * 11, "Closed SimPos: " + IntegerToString(stats.closedSimulatedPositions), clrSilver);
   SetLabel("STREAK",  x, y + step * 12, "Loss Streak:   " + IntegerToString(consecutiveLosses) +
                                         " / " + IntegerToString(maxConsecutiveLosses), lossColor);
   SetLabel("NETPL",   x, y + step * 13, "Sim Net P/L:   " + DoubleToString(stats.totalRealizedNetPL, 2) +
                                         " " + acctCurr + " (Float:" + DoubleToString(floatingPL, 2) + ")", netColor);
   SetLabel("MAXDD",   x, y + step * 14, "Max Drawdown:  " + DoubleToString(stats.maxDrawdownMoney, 2) + " " + acctCurr, clrOrange);
   SetLabel("REJECT",  x, y + step * 15, "Last Reject:   " + rejectDisplay, clrLightSalmon);

   ChartRedraw(m_chartId);
  }

//+------------------------------------------------------------------+
//| Plot BUY/SELL crossover arrow marker on chart                    |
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
   if(barTime <= 0 || (direction != SIGNAL_BUY && direction != SIGNAL_SELL))
      return;

   double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   if(point <= 0.0) point = 0.01;

   double offset = 25.0 * point;
   double price  = (direction == SIGNAL_BUY) ? (candleLow - offset) : (candleHigh + offset);

   string name = MARKER_PREFIX + IntegerToString(opportunityId) + "_" + SignalDirectionToString(direction);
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
                (accepted ? " [PHASE2 PAPER]" : " [REJECTED: " + note + "]");
   if(accepted)
     {
      tip += " | SL=" + DoubleToString(stopLoss, m_priceDigits) +
             " TP1=" + DoubleToString(takeProfit, m_priceDigits);
     }
   ObjectSetString(m_chartId, name, OBJPROP_TOOLTIP, tip);
  }

#endif // __DASHBOARD_MQH__
//+------------------------------------------------------------------+
