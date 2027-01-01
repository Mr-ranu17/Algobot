//+------------------------------------------------------------------+
//|                                              CrossoverSignal.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|     Completed-candle EMA 50 crossover signal detection engine    |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property strict

#ifndef __CROSSOVER_SIGNAL_MQH__
#define __CROSSOVER_SIGNAL_MQH__

#include "EMAIndicator.mqh"

//+------------------------------------------------------------------+
//| Signal direction enumeration                                     |
//+------------------------------------------------------------------+
enum ENUM_SIGNAL_DIRECTION
  {
   SIGNAL_NONE = 0,
   SIGNAL_BUY  = 1,
   SIGNAL_SELL = -1
  };

//+------------------------------------------------------------------+
//| Crossover signal snapshot                                        |
//+------------------------------------------------------------------+
struct SCrossoverSignal
  {
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalCandleTime;     // Bar 1 open time
   double                previousClose;        // Bar 2 close
   double                latestClose;          // Bar 1 close
   double                previousEMA;          // Bar 2 EMA 50
   double                latestEMA;            // Bar 1 EMA 50
   double                crossoverHigh;        // Bar 1 high
   double                crossoverLow;         // Bar 1 low
   bool                  isNewBar;             // True if Bar 1 had not been evaluated yet
   bool                  validData;            // True if bars and EMA were valid
   string                statusMessage;        // Diagnostic / error note
  };

//+------------------------------------------------------------------+
//| Helper: convert signal direction to readable string              |
//+------------------------------------------------------------------+
string SignalDirectionToString(const ENUM_SIGNAL_DIRECTION dir)
  {
   if(dir == SIGNAL_BUY)  return "BUY";
   if(dir == SIGNAL_SELL) return "SELL";
   return "NONE";
  }

//+------------------------------------------------------------------+
//| Class CCrossoverSignal                                           |
//| Evaluates Bar 2 and Bar 1 once per completed M5 candle.          |
//+------------------------------------------------------------------+
class CCrossoverSignal
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   datetime          m_lastEvaluatedBarTime;   // Open time of last evaluated Bar 1

   void              ResetSignalStruct(SCrossoverSignal &sig) const;

public:
                     CCrossoverSignal(void);

   void              Init(const string symbol, const ENUM_TIMEFRAMES timeframe, const datetime lastEvaluatedBarTime = 0);
   void              SetLastEvaluatedBarTime(const datetime barTime) { m_lastEvaluatedBarTime = barTime; }
   datetime          GetLastEvaluatedBarTime(void) const { return m_lastEvaluatedBarTime; }

   //--- Evaluate completed candles only (Bar 2 & Bar 1). Never uses Bar 0 for confirmation.
   bool              Evaluate(const CEMAIndicator &ema, SCrossoverSignal &outSignal);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CCrossoverSignal::CCrossoverSignal(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_lastEvaluatedBarTime(0)
  {
  }

//+------------------------------------------------------------------+
//| Initialize signal detector                                       |
//+------------------------------------------------------------------+
void CCrossoverSignal::Init(const string symbol, const ENUM_TIMEFRAMES timeframe, const datetime lastEvaluatedBarTime)
  {
   m_symbol               = symbol;
   m_timeframe            = timeframe;
   m_lastEvaluatedBarTime = lastEvaluatedBarTime;
  }

//+------------------------------------------------------------------+
//| Reset output structure                                           |
//+------------------------------------------------------------------+
void CCrossoverSignal::ResetSignalStruct(SCrossoverSignal &sig) const
  {
   sig.direction        = SIGNAL_NONE;
   sig.signalCandleTime = 0;
   sig.previousClose    = 0.0;
   sig.latestClose      = 0.0;
   sig.previousEMA      = 0.0;
   sig.latestEMA        = 0.0;
   sig.crossoverHigh    = 0.0;
   sig.crossoverLow     = 0.0;
   sig.isNewBar         = false;
   sig.validData        = false;
   sig.statusMessage    = "";
  }

//+------------------------------------------------------------------+
//| Evaluate crossover on newly completed M5 candle                  |
//+------------------------------------------------------------------+
bool CCrossoverSignal::Evaluate(const CEMAIndicator &ema, SCrossoverSignal &outSignal)
  {
   ResetSignalStruct(outSignal);

   //--- Fast O(1) bar check before copying arrays on every tick
   datetime fastBar1Time = iTime(m_symbol, m_timeframe, 1);
   if(fastBar1Time > 0 && fastBar1Time <= m_lastEvaluatedBarTime)
     {
      outSignal.validData     = true;
      outSignal.isNewBar      = false;
      outSignal.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   //--- Copy completed bars only: startShift = 1, count = 2 -> Bar 1 and Bar 2
   MqlRates rates[];
   ArrayResize(rates, 2);
   ArraySetAsSeries(rates, true);

   ResetLastError();
   int copied = CopyRates(m_symbol, m_timeframe, 1, 2, rates);
   if(copied != 2)
     {
      outSignal.statusMessage = "Failed to copy completed MqlRates (bars 1 & 2). Error=" + IntegerToString(GetLastError());
      return false;
     }

   //--- Ensure Bar 1 has not already been evaluated
   datetime latestCompletedTime = rates[0].time;
   if(latestCompletedTime <= m_lastEvaluatedBarTime)
     {
      outSignal.validData     = true;
      outSignal.isNewBar      = false;
      outSignal.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   //--- Fetch EMA values strictly for Bar 1 and Bar 2
   double latestEMA = 0.0, previousEMA = 0.0;
   string reason = "";
   if(!ema.GetCompletedPair(latestEMA, previousEMA, reason))
     {
      //--- Do NOT mark bar as evaluated yet so it can retry once EMA buffers finish syncing
      outSignal.statusMessage = reason;
      return false;
     }

   //--- Validate OHLC sanity
   double prevClose  = rates[1].close;
   double latestClose = rates[0].close;
   double latestHigh = rates[0].high;
   double latestLow  = rates[0].low;

   if(!MathIsValidNumber(prevClose) || !MathIsValidNumber(latestClose) ||
      !MathIsValidNumber(latestHigh) || !MathIsValidNumber(latestLow) ||
      prevClose <= 0.0 || latestClose <= 0.0 || latestHigh <= 0.0 || latestLow <= 0.0 ||
      latestHigh < latestLow)
     {
      outSignal.statusMessage = "Invalid OHLC values on completed bars";
      return false;
     }

   //--- Mark Bar 1 as evaluated now that both price and EMA data are confirmed valid
   m_lastEvaluatedBarTime = latestCompletedTime;

   outSignal.isNewBar         = true;
   outSignal.validData        = true;
   outSignal.signalCandleTime = latestCompletedTime;
   outSignal.previousClose    = prevClose;
   outSignal.latestClose      = latestClose;
   outSignal.previousEMA      = previousEMA;
   outSignal.latestEMA        = latestEMA;
   outSignal.crossoverHigh    = latestHigh;
   outSignal.crossoverLow     = latestLow;

   //--- Phase 1 Crossover Rules (No pullback logic):
   //--- BUY:  PreviousClose <= PreviousEMA AND LatestClose > LatestEMA
   //--- SELL: PreviousClose >= PreviousEMA AND LatestClose < LatestEMA
   bool isBuy  = (prevClose <= previousEMA) && (latestClose > latestEMA);
   bool isSell = (prevClose >= previousEMA) && (latestClose < latestEMA);

   if(isBuy && !isSell)
     {
      outSignal.direction     = SIGNAL_BUY;
      outSignal.statusMessage = "Bullish EMA50 crossover confirmed";
      return true;
     }

   if(isSell && !isBuy)
     {
      outSignal.direction     = SIGNAL_SELL;
      outSignal.statusMessage = "Bearish EMA50 crossover confirmed";
      return true;
     }

   outSignal.direction     = SIGNAL_NONE;
   outSignal.statusMessage = "No crossover on completed bar";
   return false;
  }

#endif // __CROSSOVER_SIGNAL_MQH__
//+------------------------------------------------------------------+
