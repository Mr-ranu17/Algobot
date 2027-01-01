//+------------------------------------------------------------------+
//|                                               VWAPCalculator.mqh |
//|                     XAUUSD VWAP + 9 EMA EA - Phase 4.6           |
//|   Internal session-anchored Tick-Volume Typical Price VWAP       |
//|   Typical Price = (High + Low + Close) / 3                       |
//|   VWAP = Sum(Typical Price * Tick Volume) / Sum(Tick Volume)     |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_VWAP_CALCULATOR_MQH__
#define __P4_VWAP_CALCULATOR_MQH__

//+------------------------------------------------------------------+
class CVWAPCalculator
  {
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   int             m_resetHour;      // Broker server hour [0..23]
   int             m_minSessionBars; // Minimum valid-volume bars before ready
   int             m_maxSessionBars; // Lookback bound covering >1 trading session

   int             ComputeSessionKey(const datetime barTime) const;
   bool            CalculateSessionVWAPAtShift(const MqlRates &rates[],
                                               const int totalRates,
                                               const int targetShiftIdx,
                                               double &outVWAP,
                                               int &outBarsUsed,
                                               long &outSessionVolume) const;

public:
                   CVWAPCalculator(void);

   void            Init(const string symbol,
                        const ENUM_TIMEFRAMES timeframe,
                        const int resetHour = 0,
                        const int minSessionBars = 3);

   int             GetResetHour(void) const { return m_resetHour; }

   //--- Computes VWAP on completed Bar 1 & Bar 2 strictly without substituting synthetic methods
   bool            GetCompletedPair(double &outLatestVWAP,
                                    double &outPreviousVWAP,
                                    int &outLatestSessionBars,
                                    long &outLatestSessionVol,
                                    string &outStatusReason) const;
  };

//+------------------------------------------------------------------+
CVWAPCalculator::CVWAPCalculator(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_resetHour(0),
     m_minSessionBars(3),
     m_maxSessionBars(1600)
  {
  }

//+------------------------------------------------------------------+
void CVWAPCalculator::Init(const string symbol,
                           const ENUM_TIMEFRAMES timeframe,
                           const int resetHour,
                           const int minSessionBars)
  {
   m_symbol         = symbol;
   m_timeframe      = timeframe;
   m_resetHour      = MathMax(0, MathMin(23, resetHour));
   m_minSessionBars = MathMax(1, minSessionBars);

   int tfSec = PeriodSeconds(m_timeframe);
   if(tfSec <= 0) tfSec = 300;
   //--- Cover at least 2 full 24h sessions to span midnight/reset transitions cleanly
   m_maxSessionBars = MathMax(300, MathMin(3200, (86400 * 2) / tfSec + 50));
  }

//+------------------------------------------------------------------+
int CVWAPCalculator::ComputeSessionKey(const datetime barTime) const
  {
   datetime shifted = (datetime)((long)barTime - (long)m_resetHour * 3600);
   MqlDateTime m;
   TimeToStruct(shifted, m);
   return m.year * 10000 + m.mon * 100 + m.day;
  }

//+------------------------------------------------------------------+
bool CVWAPCalculator::CalculateSessionVWAPAtShift(const MqlRates &rates[],
                                                  const int totalRates,
                                                  const int targetShiftIdx,
                                                  double &outVWAP,
                                                  int &outBarsUsed,
                                                  long &outSessionVolume) const
  {
   outVWAP          = 0.0;
   outBarsUsed      = 0;
   outSessionVolume = 0;

   if(targetShiftIdx < 0 || targetShiftIdx >= totalRates)
      return false;

   int targetSessionKey = ComputeSessionKey(rates[targetShiftIdx].time);

   double sumTPV    = 0.0;
   double sumVol    = 0.0;
   int    validBars = 0;

   //--- Walk backward from target completed bar through bars sharing the same session key
   for(int i = targetShiftIdx; i < totalRates; i++)
     {
      if(ComputeSessionKey(rates[i].time) != targetSessionKey)
         break;

      long tv = rates[i].tick_volume;
      if(tv <= 0)
         continue; // Skip zero-volume tick bars safely without corrupting VWAP

      double h = rates[i].high;
      double l = rates[i].low;
      double c = rates[i].close;

      if(!MathIsValidNumber(h) || !MathIsValidNumber(l) || !MathIsValidNumber(c) ||
         h <= 0.0 || l <= 0.0 || c <= 0.0 || h < l)
         continue;

      double tp = (h + l + c) / 3.0;
      sumTPV += tp * (double)tv;
      sumVol += (double)tv;
      validBars++;
     }

   if(sumVol <= 0.0 || validBars < m_minSessionBars || !MathIsValidNumber(sumTPV))
      return false;

   double vwap = sumTPV / sumVol;
   if(!MathIsValidNumber(vwap) || vwap <= 0.0)
      return false;

   outVWAP          = vwap;
   outBarsUsed      = validBars;
   outSessionVolume = (long)sumVol;
   return true;
  }

//+------------------------------------------------------------------+
bool CVWAPCalculator::GetCompletedPair(double &outLatestVWAP,
                                       double &outPreviousVWAP,
                                       int &outLatestSessionBars,
                                       long &outLatestSessionVol,
                                       string &outStatusReason) const
  {
   outLatestVWAP        = 0.0;
   outPreviousVWAP      = 0.0;
   outLatestSessionBars = 0;
   outLatestSessionVol  = 0;
   outStatusReason      = "";

   int avail = Bars(m_symbol, m_timeframe);
   if(avail < m_minSessionBars + 5)
     {
      outStatusReason = "Insufficient history bars for VWAP warm-up (" + IntegerToString(avail) + ")";
      return false;
     }

   int toCopy = MathMin(m_maxSessionBars, avail - 1);
   if(toCopy < m_minSessionBars + 2)
     {
      outStatusReason = "Insufficient completed bars for VWAP calculation";
      return false;
     }

   MqlRates rates[];
   ArrayResize(rates, toCopy);
   ArraySetAsSeries(rates, true); // [0]=Bar1 (latest completed), [1]=Bar2 (previous completed)

   ResetLastError();
   int copied = CopyRates(m_symbol, m_timeframe, 1, toCopy, rates);
   if(copied < m_minSessionBars + 2)
     {
      outStatusReason = "Failed to copy completed rates for VWAP. Err=" + IntegerToString(GetLastError());
      return false;
     }

   int  prevBars = 0;
   long prevVol  = 0;
   if(!CalculateSessionVWAPAtShift(rates, copied, 0, outLatestVWAP, outLatestSessionBars, outLatestSessionVol))
     {
      outStatusReason = "Session VWAP warming up / missing tick volume on Bar 1";
      return false;
     }

   if(!CalculateSessionVWAPAtShift(rates, copied, 1, outPreviousVWAP, prevBars, prevVol))
     {
      outStatusReason = "Session VWAP warming up / missing tick volume on Bar 2";
      return false;
     }

   return true;
  }

#endif // __P4_VWAP_CALCULATOR_MQH__
//+------------------------------------------------------------------+
