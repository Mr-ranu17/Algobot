//+------------------------------------------------------------------+
//|                                               VWAP9EMASignal.mqh |
//|                     XAUUSD VWAP + 9 EMA EA - Phase 4.6           |
//|   Closed-candle EMA9 vs Session VWAP crossover detector          |
//|   BUY: EMA9[2] <= VWAP[2] && EMA9[1] > VWAP[1]                   |
//|   SELL: EMA9[2] >= VWAP[2] && EMA9[1] < VWAP[1]                  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_VWAP9EMA_SIGNAL_MQH__
#define __P4_VWAP9EMA_SIGNAL_MQH__

#include "..\..\Execution\ExecutionTypes.mqh"
#include "VWAPCalculator.mqh"

//+------------------------------------------------------------------+
struct SVWAP9EMASignal
  {
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalBarTime;
   double                ema9Latest;
   double                ema9Previous;
   double                vwapLatest;
   double                vwapPrevious;
   double                prevClose;
   double                latestClose;
   double                candleHigh;
   double                candleLow;
   double                candleRange;
   double                candleBody;
   double                bodyToRangeRatio;
   double                atr14;
   bool                  trendFilterEnabled;
   double                trendEMA;
   double                trendClose;
   int                   sessionBars;
   long                  sessionTickVolume;
   bool                  isNewBar;
   bool                  validData;
   string                statusMessage;
  };

//+------------------------------------------------------------------+
void ResetVWAP9EMASignal(SVWAP9EMASignal &s)
  {
   s.direction          = SIGNAL_NONE;
   s.signalBarTime      = 0;
   s.ema9Latest         = 0.0;
   s.ema9Previous       = 0.0;
   s.vwapLatest         = 0.0;
   s.vwapPrevious       = 0.0;
   s.prevClose          = 0.0;
   s.latestClose        = 0.0;
   s.candleHigh         = 0.0;
   s.candleLow          = 0.0;
   s.candleRange        = 0.0;
   s.candleBody         = 0.0;
   s.bodyToRangeRatio   = 0.0;
   s.atr14              = 0.0;
   s.trendFilterEnabled = false;
   s.trendEMA           = 0.0;
   s.trendClose         = 0.0;
   s.sessionBars        = 0;
   s.sessionTickVolume  = 0;
   s.isNewBar           = false;
   s.validData          = false;
   s.statusMessage      = "";
  }

//+------------------------------------------------------------------+
class CVWAP9EMASignal
  {
private:
   string           m_symbol;
   ENUM_TIMEFRAMES  m_timeframe;
   int              m_emaPeriod;
   int              m_atrPeriod;
   int              m_emaHandle;
   int              m_atrHandle;
   bool             m_enableTrendFilter;
   ENUM_TIMEFRAMES  m_trendTimeframe;
   int              m_trendEMAPeriod;
   int              m_trendEMAHandle;
   datetime         m_lastEvaluatedBarTime;
   CVWAPCalculator  m_vwap;

public:
                    CVWAP9EMASignal(void);
                   ~CVWAP9EMASignal(void);

   bool             Init(const string symbol,
                         const ENUM_TIMEFRAMES timeframe,
                         const int emaPeriod = 9,
                         const int vwapResetHour = 0,
                         const int vwapMinWarmupBars = 3,
                         const int atrPeriod = 14,
                         const datetime lastBarTime = 0,
                         const bool enableTrendFilter = false,
                         const ENUM_TIMEFRAMES trendTimeframe = PERIOD_H1,
                         const int trendEMAPeriod = 50);
   void             Deinit(void);

   void             SetLastEvaluatedBarTime(const datetime tm) { m_lastEvaluatedBarTime = tm; }
   datetime         GetLastEvaluatedBarTime(void) const { return m_lastEvaluatedBarTime; }

   //--- Completed candles only (Bar 1 and Bar 2). Zero lookahead.
   bool             Evaluate(SVWAP9EMASignal &outSig);
  };

//+------------------------------------------------------------------+
CVWAP9EMASignal::CVWAP9EMASignal(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_emaPeriod(9),
     m_atrPeriod(14),
     m_emaHandle(INVALID_HANDLE),
     m_atrHandle(INVALID_HANDLE),
     m_enableTrendFilter(false),
     m_trendTimeframe(PERIOD_H1),
     m_trendEMAPeriod(50),
     m_trendEMAHandle(INVALID_HANDLE),
     m_lastEvaluatedBarTime(0)
  {
  }

//+------------------------------------------------------------------+
CVWAP9EMASignal::~CVWAP9EMASignal(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
bool CVWAP9EMASignal::Init(const string symbol,
                           const ENUM_TIMEFRAMES timeframe,
                           const int emaPeriod,
                           const int vwapResetHour,
                           const int vwapMinWarmupBars,
                           const int atrPeriod,
                           const datetime lastBarTime,
                           const bool enableTrendFilter,
                           const ENUM_TIMEFRAMES trendTimeframe,
                           const int trendEMAPeriod)
  {
   Deinit();
   m_symbol               = symbol;
   m_timeframe            = timeframe;
   m_emaPeriod            = MathMax(2, emaPeriod);
   m_atrPeriod            = MathMax(2, atrPeriod);
   m_enableTrendFilter    = enableTrendFilter;
   m_trendTimeframe       = trendTimeframe;
   m_trendEMAPeriod       = MathMax(5, trendEMAPeriod);
   m_lastEvaluatedBarTime = lastBarTime;

   m_vwap.Init(m_symbol, m_timeframe, vwapResetHour, vwapMinWarmupBars);

   m_emaHandle = iMA(m_symbol, m_timeframe, m_emaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   m_atrHandle = iATR(m_symbol, m_timeframe, m_atrPeriod);

   if(m_emaHandle == INVALID_HANDLE || m_atrHandle == INVALID_HANDLE)
     {
      Print("[Phase4][VWAP9EMASignal] Failed to initialize indicator handles. Err=", GetLastError());
      Deinit();
      return false;
     }

   if(m_enableTrendFilter)
     {
      m_trendEMAHandle = iMA(m_symbol, m_trendTimeframe, m_trendEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
      if(m_trendEMAHandle == INVALID_HANDLE)
        {
         Print("[Phase4][VWAP9EMASignal] Failed to initialize trend EMA handle. Err=", GetLastError());
         Deinit();
         return false;
        }
     }

   return true;
  }

//+------------------------------------------------------------------+
void CVWAP9EMASignal::Deinit(void)
  {
   if(m_emaHandle != INVALID_HANDLE) { IndicatorRelease(m_emaHandle); m_emaHandle = INVALID_HANDLE; }
   if(m_atrHandle != INVALID_HANDLE) { IndicatorRelease(m_atrHandle); m_atrHandle = INVALID_HANDLE; }
   if(m_trendEMAHandle != INVALID_HANDLE) { IndicatorRelease(m_trendEMAHandle); m_trendEMAHandle = INVALID_HANDLE; }
  }

//+------------------------------------------------------------------+
bool CVWAP9EMASignal::Evaluate(SVWAP9EMASignal &outSig)
  {
   ResetVWAP9EMASignal(outSig);

   datetime fastBar1 = iTime(m_symbol, m_timeframe, 1);
   if(fastBar1 > 0 && fastBar1 <= m_lastEvaluatedBarTime)
     {
      outSig.validData     = true;
      outSig.isNewBar      = false;
      outSig.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   int reqBars = MathMax(m_emaPeriod, m_atrPeriod) + 5;
   if(Bars(m_symbol, m_timeframe) < reqBars ||
      BarsCalculated(m_emaHandle) < reqBars ||
      BarsCalculated(m_atrHandle) < reqBars)
     {
      outSig.statusMessage = "Waiting for EMA9/ATR indicator history warm-up";
      return false;
     }

   MqlRates rates[];
   ArrayResize(rates, 2);
   ArraySetAsSeries(rates, true); // [0]=Bar1, [1]=Bar2
   if(CopyRates(m_symbol, m_timeframe, 1, 2, rates) != 2)
     {
      outSig.statusMessage = "Failed to copy completed OHLC bars";
      return false;
     }

   if(rates[0].time <= m_lastEvaluatedBarTime)
     {
      outSig.validData     = true;
      outSig.isNewBar      = false;
      outSig.statusMessage = "Current completed bar already evaluated";
      return false;
     }

   double emaBuf[], atrBuf[];
   ArrayResize(emaBuf, 2); ArraySetAsSeries(emaBuf, true);
   ArrayResize(atrBuf, 1);
   if(CopyBuffer(m_emaHandle, 0, 1, 2, emaBuf) != 2 ||
      CopyBuffer(m_atrHandle, 0, 1, 1, atrBuf) != 1 ||
      emaBuf[0] == EMPTY_VALUE || emaBuf[1] == EMPTY_VALUE ||
      atrBuf[0] == EMPTY_VALUE || !MathIsValidNumber(emaBuf[0]) ||
      !MathIsValidNumber(emaBuf[1]) || !MathIsValidNumber(atrBuf[0]) ||
      emaBuf[0] <= 0.0 || emaBuf[1] <= 0.0 || atrBuf[0] <= 0.0)
     {
      outSig.statusMessage = "Invalid EMA9 or ATR values on completed bars";
      return false;
     }

   //--- Mark bar evaluated to guarantee single evaluation per bar
   m_lastEvaluatedBarTime = rates[0].time;
   outSig.isNewBar        = true;
   outSig.signalBarTime   = rates[0].time;
   outSig.ema9Latest      = emaBuf[0];
   outSig.ema9Previous    = emaBuf[1];
   outSig.prevClose       = rates[1].close;
   outSig.latestClose     = rates[0].close;
   outSig.candleHigh      = rates[0].high;
   outSig.candleLow       = rates[0].low;
   outSig.candleRange     = rates[0].high - rates[0].low;
   outSig.candleBody      = MathAbs(rates[0].close - rates[0].open);
   outSig.bodyToRangeRatio = (outSig.candleRange > 1e-12) ? (outSig.candleBody / outSig.candleRange) : 0.0;
   outSig.atr14           = atrBuf[0];

   //--- Compute internal session Typical Price VWAP for Bar 1 & Bar 2
   double vwap1 = 0.0, vwap2 = 0.0;
   int sessBars = 0; long sessVol = 0;
   string vwapReason = "";
   if(!m_vwap.GetCompletedPair(vwap1, vwap2, sessBars, sessVol, vwapReason))
     {
      outSig.statusMessage = vwapReason;
      return false;
     }

   outSig.validData          = true;
   outSig.vwapLatest         = vwap1;
   outSig.vwapPrevious       = vwap2;
   outSig.sessionBars        = sessBars;
   outSig.sessionTickVolume  = sessVol;
   outSig.trendFilterEnabled = m_enableTrendFilter;

   if(m_enableTrendFilter && m_trendEMAHandle != INVALID_HANDLE)
     {
      int tReq = m_trendEMAPeriod + 5;
      if(Bars(m_symbol, m_trendTimeframe) >= tReq && BarsCalculated(m_trendEMAHandle) >= tReq)
        {
         // Anchor trend evaluation strictly at completed Bar 1 of signal timeframe without lookahead
         int tShift = iBarShift(m_symbol, m_trendTimeframe, rates[0].time, false);
         if(tShift < 1) tShift = 1;
         double tEma[]; double tCls[];
         ArrayResize(tEma, 1); ArrayResize(tCls, 1);
         if(CopyBuffer(m_trendEMAHandle, 0, tShift, 1, tEma) == 1 &&
            CopyClose(m_symbol, m_trendTimeframe, tShift, 1, tCls) == 1 &&
            tEma[0] != EMPTY_VALUE && MathIsValidNumber(tEma[0]) && tEma[0] > 0.0)
           {
            outSig.trendEMA   = tEma[0];
            outSig.trendClose = tCls[0];
           }
        }
     }

   //--- Exact Part 8 completed-candle crossover conditions:
   bool crossBuy  = (outSig.ema9Previous <= outSig.vwapPrevious) && (outSig.ema9Latest > outSig.vwapLatest);
   bool crossSell = (outSig.ema9Previous >= outSig.vwapPrevious) && (outSig.ema9Latest < outSig.vwapLatest);

   if(crossBuy && !crossSell)
     {
      outSig.direction     = SIGNAL_BUY;
      outSig.statusMessage = "Bullish EMA9/VWAP crossover confirmed";
      return true;
     }

   if(crossSell && !crossBuy)
     {
      outSig.direction     = SIGNAL_SELL;
      outSig.statusMessage = "Bearish EMA9/VWAP crossover confirmed";
      return true;
     }

   outSig.direction     = SIGNAL_NONE;
   outSig.statusMessage = "No EMA9 vs VWAP crossover on completed bar";
   return false;
  }

#endif // __P4_VWAP9EMA_SIGNAL_MQH__
//+------------------------------------------------------------------+
