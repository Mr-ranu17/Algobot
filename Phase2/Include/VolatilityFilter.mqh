//+------------------------------------------------------------------+
//|                                             VolatilityFilter.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   ATR, candle range, body ratio & EMA extension distance filters |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __VOLATILITY_FILTER_MQH__
#define __VOLATILITY_FILTER_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
//| Volatility diagnostics snapshot                                  |
//+------------------------------------------------------------------+
struct SVolatilityDiagnostics
  {
   bool     passed;
   double   atrValue;
   double   atrRelativeRatio;
   double   entryToEMADist;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
//| Class CVolatilityFilter                                          |
//| Computes ATR(14) diagnostics & applies optional quality filters. |
//+------------------------------------------------------------------+
class CVolatilityFilter
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_atrHandle;
   int               m_atrPeriod;

   //--- Exp 1: Candle range bounds
   bool              m_enableRangeFilter;
   double            m_minRangePrice;
   double            m_maxRangePrice;

   //--- Exp 2: ATR volatility, body ratio, and EMA extension filters
   bool              m_enableATRFilter;
   double            m_minATRPrice;
   double            m_maxATRPrice;

   bool              m_enableRelativeATRFilter;
   int               m_atrBaselineBars;
   double            m_minRelativeATRRatio;
   double            m_maxRelativeATRRatio;

   bool              m_enableBodyRatioFilter;
   double            m_minBodyRatio;

   bool              m_enableMaxEMADistFilter;
   double            m_maxEMADistATRMultiple;

public:
                     CVolatilityFilter(void);
                    ~CVolatilityFilter(void);

   bool              Init(const string symbol,
                          const ENUM_TIMEFRAMES timeframe,
                          const int atrPeriod,
                          const bool enableRangeFilter,
                          const double minRangePrice,
                          const double maxRangePrice,
                          const bool enableATRFilter,
                          const double minATRPrice,
                          const double maxATRPrice,
                          const bool enableRelativeATRFilter,
                          const int atrBaselineBars,
                          const double minRelativeATRRatio,
                          const double maxRelativeATRRatio,
                          const bool enableBodyRatioFilter,
                          const double minBodyRatio,
                          const bool enableMaxEMADistFilter,
                          const double maxEMADistATRMultiple);
   void              Deinit(void);

   bool              Evaluate(const SCrossoverSignal &sig,
                              const double plannedEntryPrice,
                              SVolatilityDiagnostics &outDiag) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CVolatilityFilter::CVolatilityFilter(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_atrHandle(INVALID_HANDLE),
     m_atrPeriod(14),
     m_enableRangeFilter(false),
     m_minRangePrice(0.0),
     m_maxRangePrice(0.0),
     m_enableATRFilter(false),
     m_minATRPrice(0.0),
     m_maxATRPrice(0.0),
     m_enableRelativeATRFilter(false),
     m_atrBaselineBars(100),
     m_minRelativeATRRatio(0.90),
     m_maxRelativeATRRatio(0.0),
     m_enableBodyRatioFilter(false),
     m_minBodyRatio(0.40),
     m_enableMaxEMADistFilter(false),
     m_maxEMADistATRMultiple(0.0)
  {
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CVolatilityFilter::~CVolatilityFilter(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
//| Initialize ATR handle and filter thresholds                      |
//+------------------------------------------------------------------+
bool CVolatilityFilter::Init(const string symbol,
                             const ENUM_TIMEFRAMES timeframe,
                             const int atrPeriod,
                             const bool enableRangeFilter,
                             const double minRangePrice,
                             const double maxRangePrice,
                             const bool enableATRFilter,
                             const double minATRPrice,
                             const double maxATRPrice,
                             const bool enableRelativeATRFilter,
                             const int atrBaselineBars,
                             const double minRelativeATRRatio,
                             const double maxRelativeATRRatio,
                             const bool enableBodyRatioFilter,
                             const double minBodyRatio,
                             const bool enableMaxEMADistFilter,
                             const double maxEMADistATRMultiple)
  {
   Deinit();

   m_symbol                  = symbol;
   m_timeframe               = timeframe;
   m_atrPeriod               = MathMax(1, atrPeriod);
   m_enableRangeFilter       = enableRangeFilter;
   m_minRangePrice           = MathMax(0.0, minRangePrice);
   m_maxRangePrice           = MathMax(0.0, maxRangePrice);
   m_enableATRFilter         = enableATRFilter;
   m_minATRPrice             = MathMax(0.0, minATRPrice);
   m_maxATRPrice             = MathMax(0.0, maxATRPrice);
   m_enableRelativeATRFilter = enableRelativeATRFilter;
   m_atrBaselineBars         = MathMax(5, atrBaselineBars);
   m_minRelativeATRRatio     = MathMax(0.0, minRelativeATRRatio);
   m_maxRelativeATRRatio     = MathMax(0.0, maxRelativeATRRatio);
   m_enableBodyRatioFilter   = enableBodyRatioFilter;
   m_minBodyRatio            = MathMax(0.0, MathMin(1.0, minBodyRatio));
   m_enableMaxEMADistFilter  = enableMaxEMADistFilter;
   m_maxEMADistATRMultiple   = MathMax(0.0, maxEMADistATRMultiple);

   m_atrHandle = iATR(m_symbol, m_timeframe, m_atrPeriod);
   if(m_atrHandle == INVALID_HANDLE)
     {
      Print("[VolatilityFilter] Failed to create iATR handle. Error=", GetLastError());
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Release ATR handle                                               |
//+------------------------------------------------------------------+
void CVolatilityFilter::Deinit(void)
  {
   if(m_atrHandle != INVALID_HANDLE)
     {
      IndicatorRelease(m_atrHandle);
      m_atrHandle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
//| Evaluate volatility diagnostics & optional quality filters       |
//+------------------------------------------------------------------+
bool CVolatilityFilter::Evaluate(const SCrossoverSignal &sig,
                                 const double plannedEntryPrice,
                                 SVolatilityDiagnostics &outDiag) const
  {
   outDiag.passed           = false;
   outDiag.atrValue         = 0.0;
   outDiag.atrRelativeRatio = 0.0;
   outDiag.entryToEMADist   = MathAbs(plannedEntryPrice - sig.latestEMA);
   outDiag.rejectReason     = "";

   bool atrReady         = false;
   bool relAtrReady      = false;
   int  availBars        = Bars(m_symbol, m_timeframe);
   int  calcAtrBars      = (m_atrHandle != INVALID_HANDLE) ? BarsCalculated(m_atrHandle) : 0;

   if(m_atrHandle != INVALID_HANDLE &&
      availBars >= m_atrPeriod + 2 &&
      calcAtrBars >= m_atrPeriod + 2)
     {
      int copyCount = (availBars >= m_atrPeriod + m_atrBaselineBars + 2 &&
                       calcAtrBars >= m_atrPeriod + m_atrBaselineBars + 2)
                      ? m_atrBaselineBars : 1;
      double atrBuf[];
      ArrayResize(atrBuf, copyCount);
      ArraySetAsSeries(atrBuf, true);
      if(CopyBuffer(m_atrHandle, 0, 1, copyCount, atrBuf) == copyCount &&
         atrBuf[0] != EMPTY_VALUE && MathIsValidNumber(atrBuf[0]) && atrBuf[0] > 0.0)
        {
         outDiag.atrValue = atrBuf[0];
         atrReady         = true;

         if(copyCount == m_atrBaselineBars)
           {
            double sum = 0.0;
            bool allValid = true;
            for(int i = 0; i < copyCount; i++)
              {
               if(atrBuf[i] == EMPTY_VALUE || !MathIsValidNumber(atrBuf[i]) || atrBuf[i] <= 0.0)
                 {
                  allValid = false;
                  break;
                 }
               sum += atrBuf[i];
              }
            if(allValid && sum > 0.0)
              {
               double meanAtr = sum / (double)copyCount;
               outDiag.atrRelativeRatio = outDiag.atrValue / meanAtr;
               relAtrReady = true;
              }
           }
        }
     }

   //--- Exp 1: Crossover candle range bounds
   if(m_enableRangeFilter)
     {
      if(m_minRangePrice > 0.0 && sig.crossoverRange < m_minRangePrice)
        {
         outDiag.rejectReason = "Candle range (" + DoubleToString(sig.crossoverRange, 2) + ") < min (" +
                                DoubleToString(m_minRangePrice, 2) + ")";
         return false;
        }
      if(m_maxRangePrice > 0.0 && sig.crossoverRange > m_maxRangePrice)
        {
         outDiag.rejectReason = "Candle range (" + DoubleToString(sig.crossoverRange, 2) + ") > max (" +
                                DoubleToString(m_maxRangePrice, 2) + ")";
         return false;
        }
     }

   //--- Exp 2a: ATR regime filter
   if(m_enableATRFilter)
     {
      if(!atrReady)
        {
         outDiag.rejectReason = "ATR indicator not ready";
         return false;
        }
      if(m_minATRPrice > 0.0 && outDiag.atrValue < m_minATRPrice)
        {
         outDiag.rejectReason = "ATR (" + DoubleToString(outDiag.atrValue, 2) + ") < min (" +
                                DoubleToString(m_minATRPrice, 2) + ")";
         return false;
        }
      if(m_maxATRPrice > 0.0 && outDiag.atrValue > m_maxATRPrice)
        {
         outDiag.rejectReason = "ATR (" + DoubleToString(outDiag.atrValue, 2) + ") > max (" +
                                DoubleToString(m_maxATRPrice, 2) + ")";
         return false;
        }
     }

   //--- Exp 2d: Scale-invariant Relative ATR filter (ATR / SMA(ATR, N))
   if(m_enableRelativeATRFilter)
     {
      if(!relAtrReady)
        {
         outDiag.rejectReason = "Relative ATR baseline (" + IntegerToString(m_atrBaselineBars) + " bars) not ready";
         return false;
        }
      if(m_minRelativeATRRatio > 0.0 && outDiag.atrRelativeRatio < m_minRelativeATRRatio)
        {
         outDiag.rejectReason = "Relative ATR ratio (" + DoubleToString(outDiag.atrRelativeRatio, 2) + ") < min (" +
                                DoubleToString(m_minRelativeATRRatio, 2) + ")";
         return false;
        }
      if(m_maxRelativeATRRatio > 0.0 && outDiag.atrRelativeRatio > m_maxRelativeATRRatio)
        {
         outDiag.rejectReason = "Relative ATR ratio (" + DoubleToString(outDiag.atrRelativeRatio, 2) + ") > max (" +
                                DoubleToString(m_maxRelativeATRRatio, 2) + ")";
         return false;
        }
     }

   //--- Exp 2b: Candle body-to-range decisiveness filter
   if(m_enableBodyRatioFilter)
     {
      if(sig.bodyToRangeRatio < m_minBodyRatio)
        {
         outDiag.rejectReason = "Body/Range ratio (" + DoubleToString(sig.bodyToRangeRatio, 2) + ") < min (" +
                                DoubleToString(m_minBodyRatio, 2) + ")";
         return false;
        }
     }

   //--- Exp 2c: Entry distance from EMA50 capped as multiple of ATR
   if(m_enableMaxEMADistFilter && m_maxEMADistATRMultiple > 0.0)
     {
      if(!atrReady)
        {
         outDiag.rejectReason = "ATR not ready for EMA extension check";
         return false;
        }
      double maxAllowed = m_maxEMADistATRMultiple * outDiag.atrValue;
      if(outDiag.entryToEMADist > maxAllowed)
        {
         outDiag.rejectReason = "Entry-to-EMA distance (" + DoubleToString(outDiag.entryToEMADist, 2) +
                                ") > " + DoubleToString(m_maxEMADistATRMultiple, 2) + "xATR (" +
                                DoubleToString(maxAllowed, 2) + ")";
         return false;
        }
     }

   outDiag.passed = true;
   return true;
  }

#endif // __VOLATILITY_FILTER_MQH__
//+------------------------------------------------------------------+
