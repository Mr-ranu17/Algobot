//+------------------------------------------------------------------+
//|                                                  TrendFilter.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   Multi-bar EMA50 slope + M15 / H1 EMA50 trend alignment filters |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __TREND_FILTER_MQH__
#define __TREND_FILTER_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
//| Trend filter diagnostic snapshot                                 |
//+------------------------------------------------------------------+
struct STrendDiagnostics
  {
   bool     passed;
   double   emaSlopeN;       // M5 EMA[1] - EMA[1 + lookback]
   double   m15Close;        // M15 completed bar close
   double   m15EMA50;        // M15 completed bar EMA 50
   double   h1Close;         // H1 completed bar close
   double   h1EMA50;         // H1 completed bar EMA 50
   string   rejectReason;
  };

//+------------------------------------------------------------------+
//| Class CTrendFilter                                               |
//| Evaluates optional multi-bar slope, M15 EMA50, and H1 EMA50.     |
//+------------------------------------------------------------------+
class CTrendFilter
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_baseTimeframe;
   int               m_emaPeriod;

   //--- Exp 3: Multi-bar M5 EMA slope
   bool              m_enableSlopeFilter;
   int               m_slopeLookbackBars;
   double            m_minAlignedSlopePrice;

   //--- Exp 4: M15 EMA 50 confirmation
   bool              m_enableM15Filter;
   int               m_m15Handle;

   //--- Exp 5: H1 EMA 50 confirmation
   bool              m_enableH1Filter;
   int               m_h1Handle;

   bool              ReadHTFBar(const ENUM_TIMEFRAMES tf,
                                const int handle,
                                double &outClose,
                                double &outEMA,
                                string &outErr) const;

public:
                     CTrendFilter(void);
                    ~CTrendFilter(void);

   bool              Init(const string symbol,
                          const ENUM_TIMEFRAMES baseTimeframe,
                          const int emaPeriod,
                          const bool enableSlopeFilter,
                          const int slopeLookbackBars,
                          const double minAlignedSlopePrice,
                          const bool enableM15Filter,
                          const bool enableH1Filter);
   void              Deinit(void);

   bool              Evaluate(const CEMAIndicator &baseEma,
                              const ENUM_SIGNAL_DIRECTION direction,
                              STrendDiagnostics &outDiag) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CTrendFilter::CTrendFilter(void)
   : m_symbol(""),
     m_baseTimeframe(PERIOD_M5),
     m_emaPeriod(50),
     m_enableSlopeFilter(false),
     m_slopeLookbackBars(10),
     m_minAlignedSlopePrice(0.0),
     m_enableM15Filter(false),
     m_m15Handle(INVALID_HANDLE),
     m_enableH1Filter(false),
     m_h1Handle(INVALID_HANDLE)
  {
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CTrendFilter::~CTrendFilter(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
//| Initialize trend filter & HTF EMA handles (always created for    |
//| diagnostic CSV logging even when filters are off)                |
//+------------------------------------------------------------------+
bool CTrendFilter::Init(const string symbol,
                        const ENUM_TIMEFRAMES baseTimeframe,
                        const int emaPeriod,
                        const bool enableSlopeFilter,
                        const int slopeLookbackBars,
                        const double minAlignedSlopePrice,
                        const bool enableM15Filter,
                        const bool enableH1Filter)
  {
   Deinit();

   m_symbol               = symbol;
   m_baseTimeframe        = baseTimeframe;
   m_emaPeriod            = emaPeriod;
   m_enableSlopeFilter    = enableSlopeFilter;
   m_slopeLookbackBars    = MathMax(1, slopeLookbackBars);
   m_minAlignedSlopePrice = MathMax(0.0, minAlignedSlopePrice);
   m_enableM15Filter      = enableM15Filter;
   m_enableH1Filter       = enableH1Filter;

   m_m15Handle = iMA(m_symbol, PERIOD_M15, m_emaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(m_m15Handle == INVALID_HANDLE)
     {
      Print("[TrendFilter] Failed to create M15 iMA handle. Error=", GetLastError());
      return false;
     }

   m_h1Handle = iMA(m_symbol, PERIOD_H1, m_emaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(m_h1Handle == INVALID_HANDLE)
     {
      Print("[TrendFilter] Failed to create H1 iMA handle. Error=", GetLastError());
      Deinit();
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Release HTF indicator handles                                    |
//+------------------------------------------------------------------+
void CTrendFilter::Deinit(void)
  {
   if(m_m15Handle != INVALID_HANDLE)
     {
      IndicatorRelease(m_m15Handle);
      m_m15Handle = INVALID_HANDLE;
     }
   if(m_h1Handle != INVALID_HANDLE)
     {
      IndicatorRelease(m_h1Handle);
      m_h1Handle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
//| Read latest completed HTF candle close & EMA50 (shift 1 only)    |
//+------------------------------------------------------------------+
bool CTrendFilter::ReadHTFBar(const ENUM_TIMEFRAMES tf,
                              const int handle,
                              double &outClose,
                              double &outEMA,
                              string &outErr) const
  {
   outClose = 0.0;
   outEMA   = 0.0;
   outErr   = "";

   if(handle == INVALID_HANDLE)
     {
      outErr = EnumToString(tf) + " EMA handle invalid";
      return false;
     }

   if(Bars(m_symbol, tf) < m_emaPeriod + 2 || BarsCalculated(handle) < m_emaPeriod + 2)
     {
      outErr = EnumToString(tf) + " history/EMA not ready";
      return false;
     }

   double emaBuf[];
   ArrayResize(emaBuf, 1);
   if(CopyBuffer(handle, 0, 1, 1, emaBuf) != 1 || emaBuf[0] == EMPTY_VALUE || !MathIsValidNumber(emaBuf[0]))
     {
      outErr = "Failed to copy " + EnumToString(tf) + " EMA bar 1";
      return false;
     }

   MqlRates rates[];
   ArrayResize(rates, 1);
   if(CopyRates(m_symbol, tf, 1, 1, rates) != 1 || !MathIsValidNumber(rates[0].close) || rates[0].close <= 0.0)
     {
      outErr = "Failed to copy " + EnumToString(tf) + " bar 1 close";
      return false;
     }

   outClose = rates[0].close;
   outEMA   = emaBuf[0];
   return true;
  }

//+------------------------------------------------------------------+
//| Populate diagnostics and enforce active trend filters            |
//+------------------------------------------------------------------+
bool CTrendFilter::Evaluate(const CEMAIndicator &baseEma,
                            const ENUM_SIGNAL_DIRECTION direction,
                            STrendDiagnostics &outDiag) const
  {
   outDiag.passed       = false;
   outDiag.emaSlopeN    = 0.0;
   outDiag.m15Close     = 0.0;
   outDiag.m15EMA50     = 0.0;
   outDiag.h1Close      = 0.0;
   outDiag.h1EMA50      = 0.0;
   outDiag.rejectReason = "";

   //--- Always compute multi-bar M5 EMA slope for diagnostic logging
   double emaArr[];
   if(baseEma.GetValues(1, m_slopeLookbackBars + 1, emaArr))
      outDiag.emaSlopeN = emaArr[0] - emaArr[m_slopeLookbackBars];
   else if(m_enableSlopeFilter)
     {
      outDiag.rejectReason = "Insufficient M5 EMA history for slope lookback";
      return false;
     }

   //--- Always capture M15 & H1 Bar 1 Close/EMA50 when available for diagnostics
   string m15Err = "", h1Err = "";
   bool m15Ok = ReadHTFBar(PERIOD_M15, m_m15Handle, outDiag.m15Close, outDiag.m15EMA50, m15Err);
   bool h1Ok  = ReadHTFBar(PERIOD_H1, m_h1Handle, outDiag.h1Close, outDiag.h1EMA50, h1Err);

   //--- Exp 3: Multi-bar M5 EMA slope filter
   if(m_enableSlopeFilter)
     {
      double alignedSlope = (direction == SIGNAL_BUY) ? outDiag.emaSlopeN : -outDiag.emaSlopeN;
      if(m_minAlignedSlopePrice <= 0.0)
        {
         if(alignedSlope <= 0.0)
           {
            outDiag.rejectReason = "Multi-bar EMA50 slope (" + DoubleToString(outDiag.emaSlopeN, 2) + ") opposes direction";
            return false;
           }
        }
      else if(alignedSlope < m_minAlignedSlopePrice)
        {
         outDiag.rejectReason = "Aligned EMA50 slope (" + DoubleToString(alignedSlope, 2) + ") < min (" +
                                DoubleToString(m_minAlignedSlopePrice, 2) + ")";
         return false;
        }
     }

   //--- Exp 4: M15 EMA 50 alignment filter
   if(m_enableM15Filter)
     {
      if(!m15Ok)
        {
         outDiag.rejectReason = m15Err;
         return false;
        }
      if(direction == SIGNAL_BUY && outDiag.m15Close <= outDiag.m15EMA50)
        {
         outDiag.rejectReason = "M15 Close (" + DoubleToString(outDiag.m15Close, 2) + ") <= M15 EMA50 (" +
                                DoubleToString(outDiag.m15EMA50, 2) + ")";
         return false;
        }
      if(direction == SIGNAL_SELL && outDiag.m15Close >= outDiag.m15EMA50)
        {
         outDiag.rejectReason = "M15 Close (" + DoubleToString(outDiag.m15Close, 2) + ") >= M15 EMA50 (" +
                                DoubleToString(outDiag.m15EMA50, 2) + ")";
         return false;
        }
     }

   //--- Exp 5: H1 EMA 50 alignment filter
   if(m_enableH1Filter)
     {
      if(!h1Ok)
        {
         outDiag.rejectReason = h1Err;
         return false;
        }
      if(direction == SIGNAL_BUY && outDiag.h1Close <= outDiag.h1EMA50)
        {
         outDiag.rejectReason = "H1 Close (" + DoubleToString(outDiag.h1Close, 2) + ") <= H1 EMA50 (" +
                                DoubleToString(outDiag.h1EMA50, 2) + ")";
         return false;
        }
      if(direction == SIGNAL_SELL && outDiag.h1Close >= outDiag.h1EMA50)
        {
         outDiag.rejectReason = "H1 Close (" + DoubleToString(outDiag.h1Close, 2) + ") >= H1 EMA50 (" +
                                DoubleToString(outDiag.h1EMA50, 2) + ")";
         return false;
        }
     }

   outDiag.passed = true;
   return true;
  }

#endif // __TREND_FILTER_MQH__
//+------------------------------------------------------------------+
