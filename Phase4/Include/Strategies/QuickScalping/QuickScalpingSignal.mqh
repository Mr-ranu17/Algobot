//+------------------------------------------------------------------+
//|                                          QuickScalpingSignal.mqh |
//|                     XAUUSD Quick Scalping EA - Phase 4.5         |
//|   M5 trend bias + M1 closed-candle pullback & momentum confirmation|
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_QUICK_SCALPING_SIGNAL_MQH__
#define __P4_QUICK_SCALPING_SIGNAL_MQH__

#include "..\..\Execution\ExecutionTypes.mqh"

//+------------------------------------------------------------------+
struct SQuickScalpSignal
  {
   ENUM_SIGNAL_DIRECTION direction;
   datetime              signalM1BarTime;
   double                m5FastEMA;
   double                m5SlowEMA;
   double                m5Close;
   double                m1EMA;
   double                m1ATR;
   double                m1PrevClose;
   double                m1PrevOpen;
   double                m1LatestClose;
   double                m1LatestOpen;
   double                m1LatestHigh;
   double                m1LatestLow;
   double                m1BodyRatio;
   bool                  isNewBar;
   bool                  validData;
   string                statusMessage;
  };

//+------------------------------------------------------------------+
void ResetQuickScalpSignal(SQuickScalpSignal &s)
  {
   s.direction       = SIGNAL_NONE;
   s.signalM1BarTime = 0;
   s.m5FastEMA       = 0.0;
   s.m5SlowEMA       = 0.0;
   s.m5Close         = 0.0;
   s.m1EMA           = 0.0;
   s.m1ATR           = 0.0;
   s.m1PrevClose     = 0.0;
   s.m1PrevOpen      = 0.0;
   s.m1LatestClose   = 0.0;
   s.m1LatestOpen    = 0.0;
   s.m1LatestHigh    = 0.0;
   s.m1LatestLow     = 0.0;
   s.m1BodyRatio     = 0.0;
   s.isNewBar        = false;
   s.validData       = false;
   s.statusMessage   = "";
  }

//+------------------------------------------------------------------+
class CQuickScalpingSignal
  {
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_biasTimeframe;
   ENUM_TIMEFRAMES m_entryTimeframe;
   int             m_m5FastPeriod;
   int             m_m5SlowPeriod;
   int             m_m1EmaPeriod;
   int             m_m1AtrPeriod;
   double          m_minM1BodyRatio;
   double          m_pullbackTouchATRMult;

   int             m_hM5Fast;
   int             m_hM5Slow;
   int             m_hM1Ema;
   int             m_hM1Atr;
   datetime        m_lastEvaluatedM1BarTime;

public:
            CQuickScalpingSignal(void);
           ~CQuickScalpingSignal(void);

   bool     Init(const string symbol,
                 const int m5FastPeriod = 9,
                 const int m5SlowPeriod = 21,
                 const int m1EmaPeriod = 9,
                 const int m1AtrPeriod = 14,
                 const double minM1BodyRatio = 0.40,
                 const double pullbackTouchATRMult = 0.25,
                 const datetime lastBarTime = 0,
                 const ENUM_TIMEFRAMES biasTimeframe = PERIOD_M5,
                 const ENUM_TIMEFRAMES entryTimeframe = PERIOD_M1);
   void     Deinit(void);

   void     SetLastEvaluatedBarTime(const datetime tm) { m_lastEvaluatedM1BarTime = tm; }
   datetime GetLastEvaluatedBarTime(void) const { return m_lastEvaluatedM1BarTime; }

   //--- Completed M1/M5 bars only (shift >= 1); never uses Bar 0
   bool     Evaluate(SQuickScalpSignal &outSig);
  };

//+------------------------------------------------------------------+
CQuickScalpingSignal::CQuickScalpingSignal(void)
   : m_symbol(""),
     m_biasTimeframe(PERIOD_M5),
     m_entryTimeframe(PERIOD_M1),
     m_m5FastPeriod(9),
     m_m5SlowPeriod(21),
     m_m1EmaPeriod(9),
     m_m1AtrPeriod(14),
     m_minM1BodyRatio(0.40),
     m_pullbackTouchATRMult(0.25),
     m_hM5Fast(INVALID_HANDLE),
     m_hM5Slow(INVALID_HANDLE),
     m_hM1Ema(INVALID_HANDLE),
     m_hM1Atr(INVALID_HANDLE),
     m_lastEvaluatedM1BarTime(0)
  {
  }

//+------------------------------------------------------------------+
CQuickScalpingSignal::~CQuickScalpingSignal(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
bool CQuickScalpingSignal::Init(const string symbol,
                                const int m5FastPeriod,
                                const int m5SlowPeriod,
                                const int m1EmaPeriod,
                                const int m1AtrPeriod,
                                const double minM1BodyRatio,
                                const double pullbackTouchATRMult,
                                const datetime lastBarTime,
                                const ENUM_TIMEFRAMES biasTimeframe,
                                const ENUM_TIMEFRAMES entryTimeframe)
  {
   Deinit();
   m_symbol                 = symbol;
   m_biasTimeframe          = biasTimeframe;
   m_entryTimeframe         = entryTimeframe;
   m_m5FastPeriod           = MathMax(2, m5FastPeriod);
   m_m5SlowPeriod           = MathMax(m_m5FastPeriod + 1, m5SlowPeriod);
   m_m1EmaPeriod            = MathMax(2, m1EmaPeriod);
   m_m1AtrPeriod            = MathMax(2, m1AtrPeriod);
   m_minM1BodyRatio         = MathMax(0.0, MathMin(1.0, minM1BodyRatio));
   m_pullbackTouchATRMult   = MathMax(0.0, pullbackTouchATRMult);
   m_lastEvaluatedM1BarTime = lastBarTime;

   m_hM5Fast = iMA(m_symbol, m_biasTimeframe,  m_m5FastPeriod, 0, MODE_EMA, PRICE_CLOSE);
   m_hM5Slow = iMA(m_symbol, m_biasTimeframe,  m_m5SlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
   m_hM1Ema  = iMA(m_symbol, m_entryTimeframe, m_m1EmaPeriod,  0, MODE_EMA, PRICE_CLOSE);
   m_hM1Atr  = iATR(m_symbol, m_entryTimeframe, m_m1AtrPeriod);

   if(m_hM5Fast == INVALID_HANDLE || m_hM5Slow == INVALID_HANDLE ||
      m_hM1Ema  == INVALID_HANDLE || m_hM1Atr  == INVALID_HANDLE)
     {
      Print("[Phase4][QuickScalpSignal] Failed to initialize indicator handles. Err=", GetLastError());
      Deinit();
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
void CQuickScalpingSignal::Deinit(void)
  {
   if(m_hM5Fast != INVALID_HANDLE) { IndicatorRelease(m_hM5Fast); m_hM5Fast = INVALID_HANDLE; }
   if(m_hM5Slow != INVALID_HANDLE) { IndicatorRelease(m_hM5Slow); m_hM5Slow = INVALID_HANDLE; }
   if(m_hM1Ema  != INVALID_HANDLE) { IndicatorRelease(m_hM1Ema);  m_hM1Ema  = INVALID_HANDLE; }
   if(m_hM1Atr  != INVALID_HANDLE) { IndicatorRelease(m_hM1Atr);  m_hM1Atr  = INVALID_HANDLE; }
  }

//+------------------------------------------------------------------+
bool CQuickScalpingSignal::Evaluate(SQuickScalpSignal &outSig)
  {
   ResetQuickScalpSignal(outSig);

   datetime fastBar1 = iTime(m_symbol, m_entryTimeframe, 1);
   if(fastBar1 > 0 && fastBar1 <= m_lastEvaluatedM1BarTime)
     {
      outSig.validData     = true;
      outSig.isNewBar      = false;
      outSig.statusMessage = "Current completed entry bar already evaluated";
      return false;
     }

   if(Bars(m_symbol, m_biasTimeframe) < m_m5SlowPeriod + 5 ||
      Bars(m_symbol, m_entryTimeframe) < MathMax(m_m1EmaPeriod, m_m1AtrPeriod) + 5 ||
      BarsCalculated(m_hM5Fast) < m_m5SlowPeriod + 3 ||
      BarsCalculated(m_hM5Slow) < m_m5SlowPeriod + 3 ||
      BarsCalculated(m_hM1Ema)  < m_m1EmaPeriod + 3 ||
      BarsCalculated(m_hM1Atr)  < m_m1AtrPeriod + 3)
     {
      outSig.statusMessage = "Waiting for Bias/Entry indicator warm-up";
      return false;
     }

   MqlRates m1Rates[];
   ArrayResize(m1Rates, 2);
   ArraySetAsSeries(m1Rates, true); // [0]=Bar1, [1]=Bar2
   if(CopyRates(m_symbol, m_entryTimeframe, 1, 2, m1Rates) != 2)
     {
      outSig.statusMessage = "Failed to copy entry completed rates";
      return false;
     }

   if(m1Rates[0].time <= m_lastEvaluatedM1BarTime)
     {
      outSig.validData     = true;
      outSig.isNewBar      = false;
      outSig.statusMessage = "Current completed entry bar already evaluated";
      return false;
     }

   MqlRates m5Rates[];
   ArrayResize(m5Rates, 1);
   if(CopyRates(m_symbol, m_biasTimeframe, 1, 1, m5Rates) != 1)
     {
      outSig.statusMessage = "Failed to copy bias completed rate";
      return false;
     }

   double bM5Fast[], bM5Slow[], bM1Ema[], bM1Atr[];
   ArrayResize(bM5Fast, 1); ArrayResize(bM5Slow, 1);
   ArrayResize(bM1Ema, 2);  ArraySetAsSeries(bM1Ema, true);
   ArrayResize(bM1Atr, 1);

   if(CopyBuffer(m_hM5Fast, 0, 1, 1, bM5Fast) != 1 ||
      CopyBuffer(m_hM5Slow, 0, 1, 1, bM5Slow) != 1 ||
      CopyBuffer(m_hM1Ema,  0, 1, 2, bM1Ema)  != 2 ||
      CopyBuffer(m_hM1Atr,  0, 1, 1, bM1Atr)  != 1)
     {
      outSig.statusMessage = "Failed to copy M1/M5 indicator buffers";
      return false;
     }

   m_lastEvaluatedM1BarTime = m1Rates[0].time;

   double rng = m1Rates[0].high - m1Rates[0].low;
   double body = MathAbs(m1Rates[0].close - m1Rates[0].open);

   outSig.signalM1BarTime = m1Rates[0].time;
   outSig.m5FastEMA       = bM5Fast[0];
   outSig.m5SlowEMA       = bM5Slow[0];
   outSig.m5Close         = m5Rates[0].close;
   outSig.m1EMA           = bM1Ema[0];
   outSig.m1ATR           = bM1Atr[0];
   outSig.m1PrevClose     = m1Rates[1].close;
   outSig.m1PrevOpen      = m1Rates[1].open;
   outSig.m1LatestClose   = m1Rates[0].close;
   outSig.m1LatestOpen    = m1Rates[0].open;
   outSig.m1LatestHigh    = m1Rates[0].high;
   outSig.m1LatestLow     = m1Rates[0].low;
   outSig.m1BodyRatio     = (rng > 1e-12) ? (body / rng) : 0.0;
   outSig.isNewBar        = true;
   outSig.validData       = true;

   if(outSig.m1ATR <= 0.0 || !MathIsValidNumber(outSig.m1ATR) || rng <= 1e-12)
     {
      outSig.statusMessage = "Invalid ATR or zero-range M1 candle";
      return false;
     }

   //--- 1. M5 directional bias
   bool m5BullBias = (outSig.m5FastEMA > outSig.m5SlowEMA) && (outSig.m5Close > outSig.m5FastEMA);
   bool m5BearBias = (outSig.m5FastEMA < outSig.m5SlowEMA) && (outSig.m5Close < outSig.m5FastEMA);

   double touchTol = m_pullbackTouchATRMult * outSig.m1ATR;

   //--- 2. M1 pullback touch/dip + fresh bullish/bearish momentum close
   bool m1BullPullback = (m1Rates[1].close <= bM1Ema[1] + touchTol) ||
                         (m1Rates[0].low <= outSig.m1EMA + touchTol);
   bool m1BullMomentum = (m1Rates[0].close > m1Rates[0].open) &&
                         (m1Rates[0].close > outSig.m1EMA) &&
                         (m1Rates[0].close > m1Rates[1].close) &&
                         (outSig.m1BodyRatio >= m_minM1BodyRatio);

   bool m1BearPullback = (m1Rates[1].close >= bM1Ema[1] - touchTol) ||
                         (m1Rates[0].high >= outSig.m1EMA - touchTol);
   bool m1BearMomentum = (m1Rates[0].close < m1Rates[0].open) &&
                         (m1Rates[0].close < outSig.m1EMA) &&
                         (m1Rates[0].close < m1Rates[1].close) &&
                         (outSig.m1BodyRatio >= m_minM1BodyRatio);

   if(m5BullBias && m1BullPullback && m1BullMomentum)
     {
      outSig.direction     = SIGNAL_BUY;
      outSig.statusMessage = "M5 Bull Bias + M1 Pullback Momentum confirmed";
      return true;
     }

   if(m5BearBias && m1BearPullback && m1BearMomentum)
     {
      outSig.direction     = SIGNAL_SELL;
      outSig.statusMessage = "M5 Bear Bias + M1 Pullback Momentum confirmed";
      return true;
     }

   outSig.direction     = SIGNAL_NONE;
   outSig.statusMessage = "No M1 scalping pullback+momentum alignment";
   return false;
  }

#endif // __P4_QUICK_SCALPING_SIGNAL_MQH__
//+------------------------------------------------------------------+
