//+------------------------------------------------------------------+
//|                                               PositionScaler.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 2|
//|   Per-trade Risk/Reward target allocation for 3-trade groups     |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 2"
#property strict

#ifndef __POSITION_SCALER_MQH__
#define __POSITION_SCALER_MQH__

#include "DynamicStopLoss.mqh"

//+------------------------------------------------------------------+
//| Class CPositionScaler                                            |
//| Assigns uniform (Phase 1) or scaled (Exp 8) TP multiples.        |
//+------------------------------------------------------------------+
class CPositionScaler
  {
private:
   bool     m_enableScaledExits;
   double   m_baseRR;
   double   m_rr1;
   double   m_rr2;
   double   m_rr3;

public:
            CPositionScaler(void);

   void     Init(const bool enableScaledExits,
                 const double baseRR,
                 const double rr1,
                 const double rr2,
                 const double rr3);

   double   GetRRForTradeIndex(const int tradeIndex) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPositionScaler::CPositionScaler(void)
   : m_enableScaledExits(false),
     m_baseRR(3.0),
     m_rr1(1.0),
     m_rr2(2.0),
     m_rr3(3.0)
  {
  }

//+------------------------------------------------------------------+
//| Configure target R:R multiples                                   |
//+------------------------------------------------------------------+
void CPositionScaler::Init(const bool enableScaledExits,
                           const double baseRR,
                           const double rr1,
                           const double rr2,
                           const double rr3)
  {
   m_enableScaledExits = enableScaledExits;
   m_baseRR            = MathMax(0.1, baseRR);
   m_rr1               = MathMax(0.1, rr1);
   m_rr2               = MathMax(0.1, rr2);
   m_rr3               = MathMax(0.1, rr3);
  }

//+------------------------------------------------------------------+
//| Return R:R multiple for trade 0, 1, 2 (or fallback to baseRR)    |
//+------------------------------------------------------------------+
double CPositionScaler::GetRRForTradeIndex(const int tradeIndex) const
  {
   if(!m_enableScaledExits)
      return m_baseRR;

   if(tradeIndex == 0) return m_rr1;
   if(tradeIndex == 1) return m_rr2;
   if(tradeIndex == 2) return m_rr3;
   return m_baseRR;
  }

#endif // __POSITION_SCALER_MQH__
//+------------------------------------------------------------------+
