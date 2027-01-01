//+------------------------------------------------------------------+
//|                                          CandleQualityFilter.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   Crossover body-to-range & ATR-normalized candle quality checks |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_CANDLE_QUALITY_FILTER_MQH__
#define __P3_CANDLE_QUALITY_FILTER_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
struct SCandleQualityDiagnostics
  {
   bool     passed;
   double   bodyToRangeRatio;
   double   rangeToATRRatio;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
class CCandleQualityFilter
  {
private:
   bool     m_enableBodyRatio;
   double   m_minBodyRatio;

   bool     m_enableNormRangeFilter;
   double   m_minRangeATRMult;
   double   m_maxRangeATRMult;

   bool     m_enableAbsRangeFilter;
   double   m_minAbsRangePrice;
   double   m_maxAbsRangePrice;

public:
            CCandleQualityFilter(void);

   void     Init(const bool enableBodyRatio,
                 const double minBodyRatio,
                 const bool enableNormRangeFilter,
                 const double minRangeATRMult,
                 const double maxRangeATRMult,
                 const bool enableAbsRangeFilter = false,
                 const double minAbsRangePrice = 0.0,
                 const double maxAbsRangePrice = 0.0);

   bool     Evaluate(const SCrossoverSignal &sig,
                     const double atrValue,
                     const bool atrReady,
                     SCandleQualityDiagnostics &outDiag) const;
  };

//+------------------------------------------------------------------+
CCandleQualityFilter::CCandleQualityFilter(void)
   : m_enableBodyRatio(true),
     m_minBodyRatio(0.50),
     m_enableNormRangeFilter(false),
     m_minRangeATRMult(0.50),
     m_maxRangeATRMult(2.50),
     m_enableAbsRangeFilter(false),
     m_minAbsRangePrice(0.0),
     m_maxAbsRangePrice(0.0)
  {
  }

//+------------------------------------------------------------------+
void CCandleQualityFilter::Init(const bool enableBodyRatio,
                                const double minBodyRatio,
                                const bool enableNormRangeFilter,
                                const double minRangeATRMult,
                                const double maxRangeATRMult,
                                const bool enableAbsRangeFilter,
                                const double minAbsRangePrice,
                                const double maxAbsRangePrice)
  {
   m_enableBodyRatio       = enableBodyRatio;
   m_minBodyRatio          = MathMax(0.0, MathMin(1.0, minBodyRatio));
   m_enableNormRangeFilter = enableNormRangeFilter;
   m_minRangeATRMult       = MathMax(0.0, minRangeATRMult);
   m_maxRangeATRMult       = MathMax(0.0, maxRangeATRMult);
   m_enableAbsRangeFilter  = enableAbsRangeFilter;
   m_minAbsRangePrice      = MathMax(0.0, minAbsRangePrice);
   m_maxAbsRangePrice      = MathMax(0.0, maxAbsRangePrice);
  }

//+------------------------------------------------------------------+
bool CCandleQualityFilter::Evaluate(const SCrossoverSignal &sig,
                                    const double atrValue,
                                    const bool atrReady,
                                    SCandleQualityDiagnostics &outDiag) const
  {
   outDiag.passed           = false;
   outDiag.bodyToRangeRatio = sig.bodyToRangeRatio;
   outDiag.rangeToATRRatio  = (atrReady && atrValue > 1e-12) ? (sig.crossoverRange / atrValue) : 0.0;
   outDiag.rejectReason     = "";

   if(sig.crossoverRange <= 0.0 || !MathIsValidNumber(sig.crossoverRange))
     {
      outDiag.rejectReason = "Zero-range crossover candle";
      return false;
     }

   //--- 1. Primary Body / Range decisiveness filter (default >= 0.50)
   if(m_enableBodyRatio)
     {
      if(sig.bodyToRangeRatio < m_minBodyRatio)
        {
         outDiag.rejectReason = "Body/Range (" + DoubleToString(sig.bodyToRangeRatio, 2) +
                                ") < min (" + DoubleToString(m_minBodyRatio, 2) + ")";
         return false;
        }
     }

   //--- 2. Volatility-normalized candle range filter (Hypothesis B & D)
   if(m_enableNormRangeFilter)
     {
      if(!atrReady || atrValue <= 1e-12)
        {
         outDiag.rejectReason = "ATR not ready for normalized candle range filter";
         return false;
        }
      if(m_minRangeATRMult > 0.0 && outDiag.rangeToATRRatio < m_minRangeATRMult)
        {
         outDiag.rejectReason = "Range/ATR (" + DoubleToString(outDiag.rangeToATRRatio, 2) +
                                ") < min (" + DoubleToString(m_minRangeATRMult, 2) + ")";
         return false;
        }
      if(m_maxRangeATRMult > 0.0 && outDiag.rangeToATRRatio > m_maxRangeATRMult)
        {
         outDiag.rejectReason = "Range/ATR (" + DoubleToString(outDiag.rangeToATRRatio, 2) +
                                ") > max (" + DoubleToString(m_maxRangeATRMult, 2) + ")";
         return false;
        }
     }

   //--- 3. Optional absolute candle range bounds
   if(m_enableAbsRangeFilter)
     {
      if(m_minAbsRangePrice > 0.0 && sig.crossoverRange < m_minAbsRangePrice)
        {
         outDiag.rejectReason = "Candle range (" + DoubleToString(sig.crossoverRange, 2) +
                                ") < min (" + DoubleToString(m_minAbsRangePrice, 2) + ")";
         return false;
        }
      if(m_maxAbsRangePrice > 0.0 && sig.crossoverRange > m_maxAbsRangePrice)
        {
         outDiag.rejectReason = "Candle range (" + DoubleToString(sig.crossoverRange, 2) +
                                ") > max (" + DoubleToString(m_maxAbsRangePrice, 2) + ")";
         return false;
        }
     }

   outDiag.passed = true;
   return true;
  }

#endif // __P3_CANDLE_QUALITY_FILTER_MQH__
//+------------------------------------------------------------------+
