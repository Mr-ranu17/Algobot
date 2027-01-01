//+------------------------------------------------------------------+
//|                                                 EMAIndicator.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|         Wrapper for MT5 built-in iMA() EMA 50 indicator access   |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property strict

#ifndef __EMA_INDICATOR_MQH__
#define __EMA_INDICATOR_MQH__

//+------------------------------------------------------------------+
//| Class CEMAIndicator                                              |
//| Manages the MT5 built-in iMA handle and reads historical values. |
//+------------------------------------------------------------------+
class CEMAIndicator
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_period;
   int               m_shift;
   ENUM_MA_METHOD    m_method;
   ENUM_APPLIED_PRICE m_appliedPrice;
   int               m_handle;

public:
                     CEMAIndicator(void);
                    ~CEMAIndicator(void);

   //--- Lifecycle
   bool              Init(const string symbol,
                          const ENUM_TIMEFRAMES timeframe,
                          const int period = 50,
                          const int shift = 0,
                          const ENUM_MA_METHOD method = MODE_EMA,
                          const ENUM_APPLIED_PRICE appliedPrice = PRICE_CLOSE);
   void              Deinit(void);

   //--- Validation & status
   bool              IsValidHandle(void) const { return (m_handle != INVALID_HANDLE); }
   int               GetHandle(void) const { return m_handle; }
   int               GetPeriod(void) const { return m_period; }
   ENUM_TIMEFRAMES   GetTimeframe(void) const { return m_timeframe; }
   string            GetSymbol(void) const { return m_symbol; }

   //--- Data readiness & retrieval
   bool              IsDataReady(const int minBarsRequired, string &outReason) const;
   bool              GetValues(const int startShift, const int count, double &outValues[]) const;
   bool              GetCompletedPair(double &outLatestEMA, double &outPreviousEMA, string &outReason) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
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
//| Destructor                                                       |
//+------------------------------------------------------------------+
CEMAIndicator::~CEMAIndicator(void)
  {
   Deinit();
  }

//+------------------------------------------------------------------+
//| Initialize built-in MT5 iMA handle                               |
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
      Print("[EMAIndicator] Invalid initialization parameters. Symbol=", symbol, " Period=", period);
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
      Print("[EMAIndicator] Failed to create iMA handle. Error=", GetLastError());
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Release indicator handle                                         |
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
//| Verify sufficient historical bars and calculated indicator data  |
//+------------------------------------------------------------------+
bool CEMAIndicator::IsDataReady(const int minBarsRequired, string &outReason) const
  {
   outReason = "";

   if(m_handle == INVALID_HANDLE)
     {
      outReason = "EMA indicator handle is invalid";
      return false;
     }

   int requiredBars = MathMax(minBarsRequired, m_period + 3);
   int availableBars = Bars(m_symbol, m_timeframe);
   if(availableBars < requiredBars)
     {
      outReason = "Insufficient symbol history bars (" + IntegerToString(availableBars) +
                  " < " + IntegerToString(requiredBars) + ")";
      return false;
     }

   int calculated = BarsCalculated(m_handle);
   if(calculated < requiredBars)
     {
      outReason = "EMA indicator still calculating (" + IntegerToString(calculated) +
                  " < " + IntegerToString(requiredBars) + ")";
      return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Copy EMA values as time-series (index 0 = current forming bar)   |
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
     {
      Print("[EMAIndicator] CopyBuffer failed. Expected=", count, " Copied=", copied, " Error=", GetLastError());
      return false;
     }

   for(int i = 0; i < count; i++)
     {
      if(outValues[i] == EMPTY_VALUE || !MathIsValidNumber(outValues[i]) || outValues[i] <= 0.0)
         return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Fetch EMA values strictly for Bar 1 (latest) and Bar 2 (prev)    |
//+------------------------------------------------------------------+
bool CEMAIndicator::GetCompletedPair(double &outLatestEMA, double &outPreviousEMA, string &outReason) const
  {
   outLatestEMA   = 0.0;
   outPreviousEMA = 0.0;

   if(!IsDataReady(m_period + 3, outReason))
      return false;

   double buffer[];
   //--- Start at shift 1 to exclude the currently forming bar (shift 0)
   if(!GetValues(1, 2, buffer))
     {
      outReason = "Failed to copy valid EMA values for completed bars 1 and 2";
      return false;
     }

   //--- With ArraySetAsSeries(true) starting at shift 1:
   //--- index 0 corresponds to Bar 1 (latest completed), index 1 corresponds to Bar 2 (previous completed)
   outLatestEMA   = buffer[0];
   outPreviousEMA = buffer[1];
   return true;
  }

#endif // __EMA_INDICATOR_MQH__
//+------------------------------------------------------------------+
