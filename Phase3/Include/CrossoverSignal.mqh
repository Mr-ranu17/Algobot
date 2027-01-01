//+------------------------------------------------------------------+
//|                                              CrossoverSignal.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|     Completed-candle EMA 50 crossover signal + OHLC diagnostics  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_CROSSOVER_SIGNAL_MQH__
#define __P3_CROSSOVER_SIGNAL_MQH__

#include "EMAIndicator.mqh"

//+------------------------------------------------------------------+
enum ENUM_SIGNAL_DIRECTION
  {
   SIGNAL_NONE = 0,
   SIGNAL_BUY  = 1,
   SIGNAL_SELL = -1
  };

//+------------------------------------------------------------------+
enum ENUM_ENTRY_SIGNAL_MODE
  {
   ENTRY_SIGNAL_CROSSOVER       = 0, // Completed-candle EMA 50 crossover
   ENTRY_SIGNAL_PULLBACK_BOUNCE = 1, // Step 3: Pure trend pullback bounce off EMA 50 (no crossover)
   ENTRY_SIGNAL_BOTH            = 2  // Both: Completed-candle EMA 50 crossover OR Pure pullback bounce
  };

//+------------------------------------------------------------------+
struct SCrossoverSignal
  {
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalCandleTime;     // Bar 1 open time
   double                previousOpen;         // Bar 2 open
   double                previousClose;        // Bar 2 close
   double                latestOpen;           // Bar 1 open
   double                latestClose;          // Bar 1 close
   double                previousEMA;          // Bar 2 EMA 50
   double                latestEMA;            // Bar 1 EMA 50
   double                crossoverHigh;        // Bar 1 high
   double                crossoverLow;         // Bar 1 low
   double                crossoverRange;       // Bar 1 High - Low
   double                crossoverBody;        // |Bar 1 Close - Open|
   double                bodyToRangeRatio;     // Body / Range (0 if zero range)
   string                prevCandleDir;        // BULL / BEAR / DOJI
   bool                  isNewBar;
   bool                  validData;
   string                statusMessage;
  };

//+------------------------------------------------------------------+
string SignalDirectionToString(const ENUM_SIGNAL_DIRECTION dir)
  {
   if(dir == SIGNAL_BUY)  return "BUY";
   if(dir == SIGNAL_SELL) return "SELL";
   return "NONE";
  }

//+------------------------------------------------------------------+
class CCrossoverSignal
  {
private:
   string                 m_symbol;
   ENUM_TIMEFRAMES        m_timeframe;
   datetime               m_lastEvaluatedBarTime;
   ENUM_ENTRY_SIGNAL_MODE m_signalMode;
   int                    m_pbTrendBars;
   double                 m_pbTouchATRMult;
   bool                   m_pbRequireRejectionCandle;

   void              ResetSignalStruct(SCrossoverSignal &sig) const;

public:
                     CCrossoverSignal(void);

   void              Init(const string symbol,
                          const ENUM_TIMEFRAMES timeframe,
                          const datetime lastEvaluatedBarTime = 0,
                          const ENUM_ENTRY_SIGNAL_MODE signalMode = ENTRY_SIGNAL_CROSSOVER,
                          const int pbTrendBars = 5,
                          const double pbTouchATRMult = 0.0,
                          const bool pbRequireRejectionCandle = true);
   void              SetLastEvaluatedBarTime(const datetime barTime) { m_lastEvaluatedBarTime = barTime; }
   datetime          GetLastEvaluatedBarTime(void) const { return m_lastEvaluatedBarTime; }

   //--- Completed candles only (Bar >= 1). Never uses Bar 0.
   bool              Evaluate(const CEMAIndicator &ema, SCrossoverSignal &outSignal, const double currentATR = 0.0);
  };

//+------------------------------------------------------------------+
CCrossoverSignal::CCrossoverSignal(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_lastEvaluatedBarTime(0),
     m_signalMode(ENTRY_SIGNAL_CROSSOVER),
     m_pbTrendBars(5),
     m_pbTouchATRMult(0.0),
     m_pbRequireRejectionCandle(true)
  {
  }

//+------------------------------------------------------------------+
void CCrossoverSignal::Init(const string symbol,
                            const ENUM_TIMEFRAMES timeframe,
                            const datetime lastEvaluatedBarTime,
                            const ENUM_ENTRY_SIGNAL_MODE signalMode,
                            const int pbTrendBars,
                            const double pbTouchATRMult,
                            const bool pbRequireRejectionCandle)
  {
   m_symbol                   = symbol;
   m_timeframe                = timeframe;
   m_lastEvaluatedBarTime     = lastEvaluatedBarTime;
   m_signalMode               = signalMode;
   m_pbTrendBars              = MathMax(1, MathMin(30, pbTrendBars));
   m_pbTouchATRMult           = MathMax(0.0, pbTouchATRMult);
   m_pbRequireRejectionCandle = pbRequireRejectionCandle;
  }

//+------------------------------------------------------------------+
void CCrossoverSignal::ResetSignalStruct(SCrossoverSignal &sig) const
  {
   sig.direction        = SIGNAL_NONE;
   sig.signalCandleTime = 0;
   sig.previousOpen     = 0.0;
   sig.previousClose    = 0.0;
   sig.latestOpen       = 0.0;
   sig.latestClose      = 0.0;
   sig.previousEMA      = 0.0;
   sig.latestEMA        = 0.0;
   sig.crossoverHigh    = 0.0;
   sig.crossoverLow     = 0.0;
   sig.crossoverRange   = 0.0;
   sig.crossoverBody    = 0.0;
   sig.bodyToRangeRatio = 0.0;
   sig.prevCandleDir    = "";
   sig.isNewBar         = false;
   sig.validData        = false;
   sig.statusMessage    = "";
  }

//+------------------------------------------------------------------+
bool CCrossoverSignal::Evaluate(const CEMAIndicator &ema, SCrossoverSignal &outSignal, const double currentATR)
  {
   ResetSignalStruct(outSignal);

   //--- Fast O(1) guard against duplicate evaluations within same bar
   datetime fastBar1Time = iTime(m_symbol, m_timeframe, 1);
   if(fastBar1Time > 0 && fastBar1Time <= m_lastEvaluatedBarTime)
     {
      outSignal.validData     = true;
      outSignal.isNewBar      = false;
      outSignal.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   int barsNeeded = (m_signalMode != ENTRY_SIGNAL_CROSSOVER) ? MathMax(2, m_pbTrendBars + 1) : 2;

   MqlRates rates[];
   ArrayResize(rates, barsNeeded);
   ArraySetAsSeries(rates, true);

   ResetLastError();
   if(CopyRates(m_symbol, m_timeframe, 1, barsNeeded, rates) != barsNeeded)
     {
      outSignal.statusMessage = "Failed to copy completed MqlRates. Error=" + IntegerToString(GetLastError());
      return false;
     }

   datetime latestCompletedTime = rates[0].time;
   if(latestCompletedTime <= m_lastEvaluatedBarTime)
     {
      outSignal.validData     = true;
      outSignal.isNewBar      = false;
      outSignal.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   string reason = "";
   if(!ema.IsDataReady(ema.GetPeriod() + barsNeeded + 2, reason))
     {
      outSignal.statusMessage = reason;
      return false;
     }

   double emaVals[];
   if(!ema.GetValues(1, barsNeeded, emaVals))
     {
      outSignal.statusMessage = "Failed to copy valid EMA values for completed bars";
      return false;
     }

   for(int i = 0; i < barsNeeded; i++)
     {
      if(!MathIsValidNumber(rates[i].open) || !MathIsValidNumber(rates[i].close) ||
         !MathIsValidNumber(rates[i].high) || !MathIsValidNumber(rates[i].low) ||
         rates[i].close <= 0.0 || rates[i].high <= 0.0 || rates[i].low <= 0.0 ||
         rates[i].high < rates[i].low)
        {
         outSignal.statusMessage = "Invalid OHLC values on completed bars";
         return false;
        }
     }

   m_lastEvaluatedBarTime = latestCompletedTime;

   double prevOpen    = rates[1].open;
   double prevClose   = rates[1].close;
   double latestOpen  = rates[0].open;
   double latestClose = rates[0].close;
   double latestHigh  = rates[0].high;
   double latestLow   = rates[0].low;
   double latestEMA   = emaVals[0];
   double previousEMA = emaVals[1];
   double rng         = latestHigh - latestLow;
   double body        = MathAbs(latestClose - latestOpen);

   outSignal.isNewBar         = true;
   outSignal.validData        = true;
   outSignal.signalCandleTime = latestCompletedTime;
   outSignal.previousOpen     = prevOpen;
   outSignal.previousClose    = prevClose;
   outSignal.latestOpen       = latestOpen;
   outSignal.latestClose      = latestClose;
   outSignal.previousEMA      = previousEMA;
   outSignal.latestEMA        = latestEMA;
   outSignal.crossoverHigh    = latestHigh;
   outSignal.crossoverLow     = latestLow;
   outSignal.crossoverRange   = rng;
   outSignal.crossoverBody    = body;
   outSignal.bodyToRangeRatio = (rng > 1e-12) ? (body / rng) : 0.0;
   outSignal.prevCandleDir    = (prevClose > prevOpen) ? "BULL" : ((prevClose < prevOpen) ? "BEAR" : "DOJI");

   bool isBuy  = false;
   bool isSell = false;

   if(m_signalMode == ENTRY_SIGNAL_CROSSOVER || m_signalMode == ENTRY_SIGNAL_BOTH)
     {
      bool crossBuy  = (prevClose <= previousEMA) && (latestClose > latestEMA);
      bool crossSell = (prevClose >= previousEMA) && (latestClose < latestEMA);
      if(crossBuy && !crossSell)
        {
         outSignal.direction     = SIGNAL_BUY;
         outSignal.statusMessage = "Bullish EMA50 crossover confirmed";
         return true;
        }
      if(crossSell && !crossBuy)
        {
         outSignal.direction     = SIGNAL_SELL;
         outSignal.statusMessage = "Bearish EMA50 crossover confirmed";
         return true;
        }
     }

   if(m_signalMode == ENTRY_SIGNAL_PULLBACK_BOUNCE || m_signalMode == ENTRY_SIGNAL_BOTH)
     {
      double touchTol = (m_pbTouchATRMult > 0.0 && currentATR > 0.0) ? (m_pbTouchATRMult * currentATR) : 0.0;

      bool allAbovePrior = true;
      bool allBelowPrior = true;
      for(int i = 1; i <= m_pbTrendBars; i++)
        {
         if(rates[i].close <= emaVals[i])
            allAbovePrior = false;
         if(rates[i].close >= emaVals[i])
            allBelowPrior = false;
        }

      bool bullRej = (!m_pbRequireRejectionCandle) || (latestClose > latestOpen);
      bool bearRej = (!m_pbRequireRejectionCandle) || (latestClose < latestOpen);

      isBuy  = allAbovePrior && (latestLow  <= latestEMA + touchTol) && (latestClose > latestEMA) && bullRej;
      isSell = allBelowPrior && (latestHigh >= latestEMA - touchTol) && (latestClose < latestEMA) && bearRej;

      if(isBuy && !isSell)
        {
         outSignal.direction     = SIGNAL_BUY;
         outSignal.statusMessage = "Bullish EMA50 trend pullback bounce confirmed";
         return true;
        }
      if(isSell && !isBuy)
        {
         outSignal.direction     = SIGNAL_SELL;
         outSignal.statusMessage = "Bearish EMA50 trend pullback bounce confirmed";
         return true;
        }
     }

   outSignal.direction     = SIGNAL_NONE;
   outSignal.statusMessage = "No signal on completed bar";
   return false;
  }

#endif // __P3_CROSSOVER_SIGNAL_MQH__
//+------------------------------------------------------------------+
