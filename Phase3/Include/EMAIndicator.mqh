//+------------------------------------------------------------------+
//|                                                 EMAIndicator.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|         Wrapper for MT5 built-in iMA() EMA 50 indicator access   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_EMA_INDICATOR_MQH__
#define __P3_EMA_INDICATOR_MQH__

//+------------------------------------------------------------------+
//| Class CEMAIndicator                                              |
//| Manages MT5 built-in iMA() handle and completed-bar EMA reads.   |
//+------------------------------------------------------------------+
class CEMAIndicator
  {
private:
   string             m_symbol;
   ENUM_TIMEFRAMES    m_timeframe;
   int                m_period;
   int                m_shift;
   ENUM_MA_METHOD     m_method;
   ENUM_APPLIED_PRICE m_appliedPrice;
   int                m_handle;

public:
                      CEMAIndicator(void);
                     ~CEMAIndicator(void);

   bool               Init(const string symbol,
                           const ENUM_TIMEFRAMES timeframe,
                           const int period = 50,
                           const int shift = 0,
                           const ENUM_MA_METHOD method = MODE_EMA,
                           const ENUM_APPLIED_PRICE appliedPrice = PRICE_CLOSE);
   void               Deinit(void);

   bool               IsValidHandle(void) const { return (m_handle != INVALID_HANDLE); }
   int                GetHandle(void) const { return m_handle; }
   int                GetPeriod(void) const { return m_period; }
   ENUM_TIMEFRAMES    GetTimeframe(void) const { return m_timeframe; }
   string             GetSymbol(void) const { return m_symbol; }

   bool               IsDataReady(const int minBarsRequired, string &outReason) const;
   bool               GetValues(const int startShift, const int count, double &outValues[]) const;
   bool               GetCompletedPair(double &outLatestEMA, double &outPreviousEMA, string &outReason) const;
  };

//+------------------------------------------------------------------+
CEMAIndicator::CEMAIndicator(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_period(50),
     m_shift(0),
     m_method(MODE_EMA),
     m_appliedPrice(PRICE_CLOSE),
     m_handle(INVALID_HANDLE)
  {
  }

//+------------------------------------------------------------------+
CEMAIndicator::~CEMAIndicator(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
bool CEMAIndicator::Init(const string symbol,
                         const ENUM_TIMEFRAMES timeframe,
                         const int period,
                         const int shift,
                         const ENUM_MA_METHOD method,
                         const ENUM_APPLIED_PRICE appliedPrice)
  {
   Deinit();

   if(symbol == "" || period <= 0)
     {
      Print("[Phase3][EMAIndicator] Invalid initialization parameters.");
      return false;
     }

   m_symbol       = symbol;
   m_timeframe    = timeframe;
   m_period       = period;
   m_shift        = shift;
   m_method       = method;
   m_appliedPrice = appliedPrice;

   m_handle = iMA(m_symbol, m_timeframe, m_period, m_shift, m_method, m_appliedPrice);
   if(m_handle == INVALID_HANDLE)
     {
      Print("[Phase3][EMAIndicator] Failed to create iMA handle. Error=", GetLastError());
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
void CEMAIndicator::Deinit(void)
  {
   if(m_handle != INVALID_HANDLE)
     {
      IndicatorRelease(m_handle);
      m_handle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
bool CEMAIndicator::IsDataReady(const int minBarsRequired, string &outReason) const
  {
   outReason = "";
   if(m_handle == INVALID_HANDLE)
     {
      outReason = "EMA indicator handle is invalid";
      return false;
     }

   int requiredBars  = MathMax(minBarsRequired, m_period + 3);
   int availableBars = Bars(m_symbol, m_timeframe);
   if(availableBars < requiredBars)
     {
      outReason = "Insufficient history bars (" + IntegerToString(availableBars) +
                  " < " + IntegerToString(requiredBars) + ")";
      return false;
     }

   int calculated = BarsCalculated(m_handle);
   if(calculated < requiredBars)
     {
      outReason = "EMA still calculating (" + IntegerToString(calculated) +
                  " < " + IntegerToString(requiredBars) + ")";
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
bool CEMAIndicator::GetValues(const int startShift, const int count, double &outValues[]) const
  {
   if(m_handle == INVALID_HANDLE || count <= 0 || startShift < 0)
      return false;

   ArrayResize(outValues, count);
   ArraySetAsSeries(outValues, true);

   ResetLastError();
   int copied = CopyBuffer(m_handle, 0, startShift, count, outValues);
   if(copied != count)
      return false;

   for(int i = 0; i < count; i++)
     {
      if(outValues[i] == EMPTY_VALUE || !MathIsValidNumber(outValues[i]) || outValues[i] <= 0.0)
         return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
bool CEMAIndicator::GetCompletedPair(double &outLatestEMA, double &outPreviousEMA, string &outReason) const
  {
   outLatestEMA   = 0.0;
   outPreviousEMA = 0.0;

   if(!IsDataReady(m_period + 3, outReason))
      return false;

   double buffer[];
   //--- Strictly start at shift 1 (Bar 1 = index 0, Bar 2 = index 1); Bar 0 excluded
   if(!GetValues(1, 2, buffer))
     {
      outReason = "Failed to copy valid EMA values for completed bars 1 and 2";
      return false;
     }

   outLatestEMA   = buffer[0];
   outPreviousEMA = buffer[1];
   return true;
  }

#endif // __P3_EMA_INDICATOR_MQH__
//+------------------------------------------------------------------+
