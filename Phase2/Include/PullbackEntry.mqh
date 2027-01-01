//+------------------------------------------------------------------+
//|                                                PullbackEntry.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   Pending pullback / breakout confirmation state machine (Exp 7) |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __PULLBACK_ENTRY_MQH__
#define __PULLBACK_ENTRY_MQH__

#include "CrossoverSignal.mqh"
#include "DynamicStopLoss.mqh"
#include "TrendFilter.mqh"
#include "VolatilityFilter.mqh"

//+------------------------------------------------------------------+
//| Pullback / confirmation entry mode                               |
//+------------------------------------------------------------------+
enum ENUM_PULLBACK_MODE
  {
   PB_DISABLED            = 0, // Immediate entry on crossover confirmation
   PB_RETRACE_PCT_OF_RISK = 1, // Wait for pullback of X% from signal price toward SL
   PB_BREAK_CROSS_EXTREME = 2  // Wait for price to break crossover High (BUY) / Low (SELL)
  };

//+------------------------------------------------------------------+
//| Pending pullback opportunity state                               |
//+------------------------------------------------------------------+
struct SPendingPullback
  {
   bool                   active;
   long                   opportunityId;
   SCrossoverSignal       signal;
   STrendDiagnostics      trendDiag;
   SVolatilityDiagnostics volDiag;
   double                 signalTickEntry;
   double                 dynamicBuffer;
   double                 stopLoss;
   double                 targetEntryPrice;
   datetime               queuedBarTime;
   int                    barsElapsed;
  };

//+------------------------------------------------------------------+
//| Class CPullbackEntry                                             |
//| Holds at most 1 pending pullback setup until entry or expiry.    |
//+------------------------------------------------------------------+
class CPullbackEntry
  {
private:
   string             m_symbol;
   ENUM_TIMEFRAMES    m_timeframe;
   ENUM_PULLBACK_MODE m_mode;
   double             m_retracePct;
   int                m_expiryBars;
   SPendingPullback   m_pending;

   void               ResetPending(void);

public:
                      CPullbackEntry(void);

   void               Init(const string symbol,
                           const ENUM_TIMEFRAMES timeframe,
                           const ENUM_PULLBACK_MODE mode,
                           const double retracePct,
                           const int expiryBars);

   bool               IsEnabled(void) const { return (m_mode != PB_DISABLED); }
   bool               HasPending(void) const { return m_pending.active; }
   void               Cancel(void) { ResetPending(); }

   bool               QueueSignal(const long oppId,
                                  const SCrossoverSignal &sig,
                                  const STrendDiagnostics &trendDiag,
                                  const SVolatilityDiagnostics &volDiag,
                                  const double signalTickEntry,
                                  const double dynamicBuffer,
                                  const double stopLoss);

   //--- Returns: 0 = waiting, 1 = triggered ready to enter, -1 = expired/invalidated
   int                CheckTick(const MqlTick &tick,
                                const datetime currentBar0Time,
                                SPendingPullback &outTriggered,
                                string &outCancelReason);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPullbackEntry::CPullbackEntry(void)
   : m_symbol(""),
     m_timeframe(PERIOD_M5),
     m_mode(PB_DISABLED),
     m_retracePct(30.0),
     m_expiryBars(3)
  {
   ResetPending();
  }

//+------------------------------------------------------------------+
//| Reset pending pullback record                                    |
//+------------------------------------------------------------------+
void CPullbackEntry::ResetPending(void)
  {
   m_pending.active           = false;
   m_pending.opportunityId    = 0;
   m_pending.signalTickEntry  = 0.0;
   m_pending.dynamicBuffer    = 0.0;
   m_pending.stopLoss         = 0.0;
   m_pending.targetEntryPrice = 0.0;
   m_pending.queuedBarTime    = 0;
   m_pending.barsElapsed      = 0;
  }

//+------------------------------------------------------------------+
//| Initialize pullback settings                                     |
//+------------------------------------------------------------------+
void CPullbackEntry::Init(const string symbol,
                          const ENUM_TIMEFRAMES timeframe,
                          const ENUM_PULLBACK_MODE mode,
                          const double retracePct,
                          const int expiryBars)
  {
   m_symbol     = symbol;
   m_timeframe  = timeframe;
   m_mode       = mode;
   m_retracePct = MathMax(1.0, MathMin(90.0, retracePct));
   m_expiryBars = MathMax(1, expiryBars);
   ResetPending();
  }

//+------------------------------------------------------------------+
//| Queue a validated crossover signal for pullback confirmation     |
//+------------------------------------------------------------------+
bool CPullbackEntry::QueueSignal(const long oppId,
                                 const SCrossoverSignal &sig,
                                 const STrendDiagnostics &trendDiag,
                                 const SVolatilityDiagnostics &volDiag,
                                 const double signalTickEntry,
                                 const double dynamicBuffer,
                                 const double stopLoss)
  {
   if(m_mode == PB_DISABLED || signalTickEntry <= 0.0 || stopLoss <= 0.0)
      return false;

   double target = 0.0;
   if(m_mode == PB_RETRACE_PCT_OF_RISK)
     {
      double riskDist = MathAbs(signalTickEntry - stopLoss);
      double offset   = riskDist * (m_retracePct / 100.0);
      if(sig.direction == SIGNAL_BUY)
         target = NormalizePriceToTick(m_symbol, signalTickEntry - offset);
      else
         target = NormalizePriceToTick(m_symbol, signalTickEntry + offset);
     }
   else if(m_mode == PB_BREAK_CROSS_EXTREME)
     {
      double tickSize = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickSize <= 0.0) tickSize = _Point;
      if(sig.direction == SIGNAL_BUY)
         target = NormalizePriceToTick(m_symbol, sig.crossoverHigh + tickSize);
      else
         target = NormalizePriceToTick(m_symbol, sig.crossoverLow - tickSize);
     }

   if(target <= 0.0)
      return false;

   m_pending.active           = true;
   m_pending.opportunityId    = oppId;
   m_pending.signal           = sig;
   m_pending.trendDiag        = trendDiag;
   m_pending.volDiag          = volDiag;
   m_pending.signalTickEntry  = signalTickEntry;
   m_pending.dynamicBuffer    = dynamicBuffer;
   m_pending.stopLoss         = stopLoss;
   m_pending.targetEntryPrice = target;
   m_pending.queuedBarTime    = iTime(m_symbol, m_timeframe, 0);
   m_pending.barsElapsed      = 0;
   return true;
  }

//+------------------------------------------------------------------+
//| Check incoming tick for pullback trigger, invalidation, or expiry|
//+------------------------------------------------------------------+
int CPullbackEntry::CheckTick(const MqlTick &tick,
                              const datetime currentBar0Time,
                              SPendingPullback &outTriggered,
                              string &outCancelReason)
  {
   outCancelReason = "";
   if(!m_pending.active)
      return 0;

   //--- Count completed M5 bars elapsed since signal queued
   if(currentBar0Time > m_pending.queuedBarTime)
     {
      m_pending.queuedBarTime = currentBar0Time;
      m_pending.barsElapsed++;
      if(m_pending.barsElapsed >= m_expiryBars)
        {
         outTriggered    = m_pending;
         outCancelReason = "Pullback confirmation expired after " + IntegerToString(m_expiryBars) + " bars";
         ResetPending();
         return -1;
        }
     }

   ENUM_SIGNAL_DIRECTION dir = m_pending.signal.direction;
   double marketEntry = (dir == SIGNAL_BUY) ? tick.ask : tick.bid;

   //--- Invalidate immediately if market breaches structural SL before entry
   if((dir == SIGNAL_BUY && tick.bid <= m_pending.stopLoss) ||
      (dir == SIGNAL_SELL && tick.ask >= m_pending.stopLoss))
     {
      outTriggered    = m_pending;
      outCancelReason = "Pullback invalidated (price reached SL before entry)";
      ResetPending();
      return -1;
     }

   bool triggered = false;
   if(m_mode == PB_RETRACE_PCT_OF_RISK)
     {
      if(dir == SIGNAL_BUY && marketEntry <= m_pending.targetEntryPrice && marketEntry > m_pending.stopLoss)
         triggered = true;
      else if(dir == SIGNAL_SELL && marketEntry >= m_pending.targetEntryPrice && marketEntry < m_pending.stopLoss)
         triggered = true;
     }
   else if(m_mode == PB_BREAK_CROSS_EXTREME)
     {
      if(dir == SIGNAL_BUY && marketEntry >= m_pending.targetEntryPrice)
         triggered = true;
      else if(dir == SIGNAL_SELL && marketEntry <= m_pending.targetEntryPrice)
         triggered = true;
     }

   if(triggered)
     {
      outTriggered = m_pending;
      ResetPending();
      return 1;
     }

   return 0;
  }

#endif // __PULLBACK_ENTRY_MQH__
//+------------------------------------------------------------------+
