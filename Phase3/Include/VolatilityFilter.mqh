//+------------------------------------------------------------------+
//|                                             VolatilityFilter.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|   ATR regime metrics, EMA extension cap & structural distance check
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_VOLATILITY_FILTER_MQH__
#define __P3_VOLATILITY_FILTER_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
struct SVolatilityDiagnostics
  {
   bool     passed;
   bool     atrReady;
   double   atrValue;           // ATR(14) at Bar 1
   double   atrRelativeRatio;   // ATR(14) / SMA(ATR, baselineBars)
   double   atrPercentilePct;   // Rolling percentile rank [0..100] of ATR(14)
   double   entryToEMADist;     // |EntryPrice - EMA50[1]|
   double   entryToEMA_ATR;     // EntryToEMADist / ATR
   double   slDistToEMA_ATR;    // |EntryPrice - StopLoss| / ATR
   string   rejectReason;
  };

//+------------------------------------------------------------------+
class CVolatilityFilter
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_atrPeriod;
   int               m_atrHandle;

   bool              m_enableATRFilter;
   double            m_minATRPrice;
   double            m_maxATRPrice;

   bool              m_enableRelATRFilter;
   int               m_atrBaselineBars;
   double            m_minRelATRRatio;
   double            m_maxRelATRRatio;

   bool              m_enableMaxEMADistFilter;
   double            m_maxEMADistATRMultiple;

   bool              m_enableMaxSLRiskATR;
   double            m_maxSLRiskATRMultiple;

   bool              m_enableATRPctFilter;
   int               m_atrPctWindow;
   double            m_minATRPct;
   double            m_maxATRPct;

public:
                     CVolatilityFilter(void);
                    ~CVolatilityFilter(void);

   bool              Init(const string symbol,
                          const ENUM_TIMEFRAMES timeframe,
                          const int atrPeriod,
                          const bool enableATRFilter,
                          const double minATRPrice,
                          const double maxATRPrice,
                          const bool enableRelATRFilter,
                          const int atrBaselineBars,
                          const double minRelATRRatio,
                          const double maxRelATRRatio,
                          const bool enableMaxEMADistFilter,
                          const double maxEMADistATRMultiple,
                          const bool enableMaxSLRiskATR,
                          const double maxSLRiskATRMultiple,
                          const bool enableATRPctFilter = false,
                          const int atrPctWindow = 500,
                          const double minATRPct = 50.0,
                          const double maxATRPct = 100.0);
   void              Deinit(void);

   bool              GetBar1ATR(double &outATR) const;

   bool              Evaluate(const SCrossoverSignal &sig,
                              const double plannedEntryPrice,
                              const double plannedStopLoss,
                              SVolatilityDiagnostics &outDiag) const;
  };

//+------------------------------------------------------------------+
CVolatilityFilter::CVolatilityFilter(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_atrPeriod(14),
     m_atrHandle(INVALID_HANDLE),
     m_enableATRFilter(false),
     m_minATRPrice(0.0),
     m_maxATRPrice(0.0),
     m_enableRelATRFilter(false),
     m_atrBaselineBars(100),
     m_minRelATRRatio(0.0),
     m_maxRelATRRatio(0.0),
     m_enableMaxEMADistFilter(false),
     m_maxEMADistATRMultiple(1.50),
     m_enableMaxSLRiskATR(false),
     m_maxSLRiskATRMultiple(3.00),
     m_enableATRPctFilter(false),
     m_atrPctWindow(500),
     m_minATRPct(50.0),
     m_maxATRPct(100.0)
  {
  }

//+------------------------------------------------------------------+
CVolatilityFilter::~CVolatilityFilter(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
bool CVolatilityFilter::Init(const string symbol,
                             const ENUM_TIMEFRAMES timeframe,
                             const int atrPeriod,
                             const bool enableATRFilter,
                             const double minATRPrice,
                             const double maxATRPrice,
                             const bool enableRelATRFilter,
                             const int atrBaselineBars,
                             const double minRelATRRatio,
                             const double maxRelATRRatio,
                             const bool enableMaxEMADistFilter,
                             const double maxEMADistATRMultiple,
                             const bool enableMaxSLRiskATR,
                             const double maxSLRiskATRMultiple,
                             const bool enableATRPctFilter,
                             const int atrPctWindow,
                             const double minATRPct,
                             const double maxATRPct)
  {
   Deinit();

   m_symbol                 = symbol;
   m_timeframe              = timeframe;
   m_atrPeriod              = MathMax(1, atrPeriod);
   m_enableATRFilter        = enableATRFilter;
   m_minATRPrice            = MathMax(0.0, minATRPrice);
   m_maxATRPrice            = MathMax(0.0, maxATRPrice);
   m_enableRelATRFilter     = enableRelATRFilter;
   m_atrBaselineBars        = MathMax(10, atrBaselineBars);
   m_minRelATRRatio         = MathMax(0.0, minRelATRRatio);
   m_maxRelATRRatio         = MathMax(0.0, maxRelATRRatio);
   m_enableMaxEMADistFilter = enableMaxEMADistFilter;
   m_maxEMADistATRMultiple  = MathMax(0.0, maxEMADistATRMultiple);
   m_enableMaxSLRiskATR     = enableMaxSLRiskATR;
   m_maxSLRiskATRMultiple   = MathMax(0.0, maxSLRiskATRMultiple);
   m_enableATRPctFilter     = enableATRPctFilter;
   m_atrPctWindow           = MathMax(50, atrPctWindow);
   m_minATRPct              = MathMax(0.0, MathMin(100.0, minATRPct));
   m_maxATRPct              = MathMax(0.0, MathMin(100.0, maxATRPct));

   m_atrHandle = iATR(m_symbol, m_timeframe, m_atrPeriod);
   if(m_atrHandle == INVALID_HANDLE)
     {
      Print("[Phase3][VolatilityFilter] Failed to create iATR handle. Error=", GetLastError());
      return false;
     }

   return true;
  }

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
bool CVolatilityFilter::Evaluate(const SCrossoverSignal &sig,
                                 const double plannedEntryPrice,
                                 const double plannedStopLoss,
                                 SVolatilityDiagnostics &outDiag) const
  {
   outDiag.passed           = false;
   outDiag.atrReady         = false;
   outDiag.atrValue         = 0.0;
   outDiag.atrRelativeRatio = 0.0;
   outDiag.atrPercentilePct = 0.0;
   outDiag.entryToEMADist   = MathAbs(plannedEntryPrice - sig.latestEMA);
   outDiag.entryToEMA_ATR   = 0.0;
   outDiag.slDistToEMA_ATR  = 0.0;
   outDiag.rejectReason     = "";

   bool relAtrReady = false;
   bool pctAtrReady = false;
   if(m_atrHandle != INVALID_HANDLE &&
      Bars(m_symbol, m_timeframe) >= (m_atrPeriod + 5) &&
      BarsCalculated(m_atrHandle) >= (m_atrPeriod + 5))
     {
      int wanted    = MathMax(m_atrBaselineBars, m_enableATRPctFilter ? m_atrPctWindow : 1);
      int availATR  = BarsCalculated(m_atrHandle) - m_atrPeriod;
      int copyCount = MathMin(wanted, MathMax(1, availATR));

      double atrBuf[];
      ArrayResize(atrBuf, copyCount);
      ArraySetAsSeries(atrBuf, true);

      if(CopyBuffer(m_atrHandle, 0, 1, copyCount, atrBuf) == copyCount &&
         atrBuf[0] != EMPTY_VALUE && MathIsValidNumber(atrBuf[0]) && atrBuf[0] > 0.0)
        {
         outDiag.atrValue        = atrBuf[0];
         outDiag.atrReady        = true;
         outDiag.entryToEMA_ATR  = outDiag.entryToEMADist / outDiag.atrValue;
         if(plannedStopLoss > 0.0)
            outDiag.slDistToEMA_ATR = MathAbs(plannedEntryPrice - plannedStopLoss) / outDiag.atrValue;

         if(copyCount >= m_atrBaselineBars)
           {
            double sum = 0.0;
            bool allValid = true;
            for(int i = 0; i < m_atrBaselineBars; i++)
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
               outDiag.atrRelativeRatio = outDiag.atrValue / (sum / (double)m_atrBaselineBars);
               relAtrReady = true;
              }
           }

         if(m_enableATRPctFilter && copyCount >= m_atrPctWindow)
           {
            int leCnt = 0;
            int validCnt = 0;
            for(int i = 0; i < m_atrPctWindow; i++)
              {
               if(atrBuf[i] != EMPTY_VALUE && MathIsValidNumber(atrBuf[i]) && atrBuf[i] > 0.0)
                 {
                  validCnt++;
                  if(atrBuf[i] <= outDiag.atrValue + 1e-12)
                     leCnt++;
                 }
              }
            if(validCnt >= (int)(m_atrPctWindow * 0.8))
              {
               outDiag.atrPercentilePct = ((double)leCnt / (double)validCnt) * 100.0;
               pctAtrReady = true;
              }
           }
        }
     }

   if(m_enableATRFilter)
     {
      if(!outDiag.atrReady)
        {
         outDiag.rejectReason = "ATR indicator not ready";
         return false;
        }
      if(m_minATRPrice > 0.0 && outDiag.atrValue < m_minATRPrice)
        {
         outDiag.rejectReason = "ATR (" + DoubleToString(outDiag.atrValue, 2) + ") < min (" + DoubleToString(m_minATRPrice, 2) + ")";
         return false;
        }
      if(m_maxATRPrice > 0.0 && outDiag.atrValue > m_maxATRPrice)
        {
         outDiag.rejectReason = "ATR (" + DoubleToString(outDiag.atrValue, 2) + ") > max (" + DoubleToString(m_maxATRPrice, 2) + ")";
         return false;
        }
     }

   if(m_enableRelATRFilter)
     {
      if(!relAtrReady)
        {
         outDiag.rejectReason = "Relative ATR baseline not ready";
         return false;
        }
      if(m_minRelATRRatio > 0.0 && outDiag.atrRelativeRatio < m_minRelATRRatio)
        {
         outDiag.rejectReason = "RelATR (" + DoubleToString(outDiag.atrRelativeRatio, 2) + ") < min (" + DoubleToString(m_minRelATRRatio, 2) + ")";
         return false;
        }
      if(m_maxRelATRRatio > 0.0 && outDiag.atrRelativeRatio > m_maxRelATRRatio)
        {
         outDiag.rejectReason = "RelATR (" + DoubleToString(outDiag.atrRelativeRatio, 2) + ") > max (" + DoubleToString(m_maxRelATRRatio, 2) + ")";
         return false;
        }
     }

   if(m_enableATRPctFilter)
     {
      if(!pctAtrReady)
        {
         outDiag.rejectReason = "ATR percentile window not ready";
         return false;
        }
      if(outDiag.atrPercentilePct < m_minATRPct)
        {
         outDiag.rejectReason = "ATR Percentile (" + DoubleToString(outDiag.atrPercentilePct, 1) + "%) < min (" +
                                DoubleToString(m_minATRPct, 1) + "%)";
         return false;
        }
      if(m_maxATRPct > 0.0 && outDiag.atrPercentilePct > m_maxATRPct)
        {
         outDiag.rejectReason = "ATR Percentile (" + DoubleToString(outDiag.atrPercentilePct, 1) + "%) > max (" +
                                DoubleToString(m_maxATRPct, 1) + "%)";
         return false;
        }
     }

   if(m_enableMaxEMADistFilter && m_maxEMADistATRMultiple > 0.0)
     {
      if(!outDiag.atrReady)
        {
         outDiag.rejectReason = "ATR not ready for EMA extension check";
         return false;
        }
      if(outDiag.entryToEMA_ATR > m_maxEMADistATRMultiple)
        {
         outDiag.rejectReason = "Entry-to-EMA (" + DoubleToString(outDiag.entryToEMA_ATR, 2) + "xATR) > max (" +
                                DoubleToString(m_maxEMADistATRMultiple, 2) + "xATR)";
         return false;
        }
     }

   if(m_enableMaxSLRiskATR && m_maxSLRiskATRMultiple > 0.0)
     {
      if(!outDiag.atrReady)
        {
         outDiag.rejectReason = "ATR not ready for max structural SL distance check";
         return false;
        }
      if(outDiag.slDistToEMA_ATR > m_maxSLRiskATRMultiple)
        {
         outDiag.rejectReason = "SL risk dist (" + DoubleToString(outDiag.slDistToEMA_ATR, 2) + "xATR) > max (" +
                                DoubleToString(m_maxSLRiskATRMultiple, 2) + "xATR)";
         return false;
        }
     }

   outDiag.passed = true;
   return true;
  }

//+------------------------------------------------------------------+
bool CVolatilityFilter::GetBar1ATR(double &outATR) const
  {
   outATR = 0.0;
   if(m_atrHandle == INVALID_HANDLE ||
      Bars(m_symbol, m_timeframe) < (m_atrPeriod + 5) ||
      BarsCalculated(m_atrHandle) < (m_atrPeriod + 5))
      return false;

   double buf[];
   ArrayResize(buf, 1);
   if(CopyBuffer(m_atrHandle, 0, 1, 1, buf) != 1 ||
      buf[0] == EMPTY_VALUE || !MathIsValidNumber(buf[0]) || buf[0] <= 0.0)
      return false;

   outATR = buf[0];
   return true;
  }

#endif // __P3_VOLATILITY_FILTER_MQH__
//+------------------------------------------------------------------+
