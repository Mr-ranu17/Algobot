//+------------------------------------------------------------------+
//|                                           StopLevelValidator.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Broker STOPS_LEVEL, FREEZE_LEVEL & tick-normalized validation  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_STOP_LEVEL_VALIDATOR_MQH__
#define __P4_STOP_LEVEL_VALIDATOR_MQH__

#include "..\Execution\ExecutionTypes.mqh"

//+------------------------------------------------------------------+
struct SStopValidationResult
  {
   bool     approved;
   double   normalizedSL;
   double   normalizedTP;
   double   minStopDistancePrice;
   double   freezeDistancePrice;
   double   slDistanceFromMarket;
   double   tpDistanceFromMarket;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
double P4NormalizePriceToTick(const string symbol, const double price)
  {
   int digits      = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

   if(tickSize > 0.0 && MathIsValidNumber(price))
     {
      double rounded = MathRound(price / tickSize) * tickSize;
      return NormalizeDouble(rounded, digits);
     }
   return NormalizeDouble(price, digits);
  }

//+------------------------------------------------------------------+
double P4NormalizePriceToSpec(const double price, const double tickSize, const int digits)
  {
   if(tickSize > 0.0 && MathIsValidNumber(price))
     {
      double rounded = MathRound(price / tickSize) * tickSize;
      return NormalizeDouble(rounded, digits);
     }
   return NormalizeDouble(price, digits);
  }

//+------------------------------------------------------------------+
class CStopLevelValidator
  {
public:
   //--- Deterministic validator usable with injected specs OR live symbol specs
   static bool ValidateAgainstSpec(const ENUM_SIGNAL_DIRECTION direction,
                                   const double bid,
                                   const double ask,
                                   const double rawSL,
                                   const double rawTP,
                                   const double point,
                                   const double tickSize,
                                   const int digits,
                                   const long stopsLevelPoints,
                                   const long freezeLevelPoints,
                                   const bool requireTP,
                                   SStopValidationResult &outResult)
     {
      outResult.approved             = false;
      outResult.normalizedSL         = 0.0;
      outResult.normalizedTP         = 0.0;
      outResult.minStopDistancePrice = 0.0;
      outResult.freezeDistancePrice  = 0.0;
      outResult.slDistanceFromMarket = 0.0;
      outResult.tpDistanceFromMarket = 0.0;
      outResult.rejectReason         = "";

      if(direction != SIGNAL_BUY && direction != SIGNAL_SELL)
        {
         outResult.rejectReason = "Invalid signal direction for stop validation";
         return false;
        }

      if(!MathIsValidNumber(bid) || !MathIsValidNumber(ask) || bid <= 0.0 || ask <= 0.0 || ask < bid)
        {
         outResult.rejectReason = "Invalid Bid/Ask quotes for stop validation";
         return false;
        }

      if(point <= 0.0 || tickSize <= 0.0 || digits < 0)
        {
         outResult.rejectReason = "Invalid symbol point/tick/digits specifications";
         return false;
        }

      if(!MathIsValidNumber(rawSL) || rawSL <= 0.0)
        {
         outResult.rejectReason = "Stop Loss must be strictly positive";
         return false;
        }

      if(requireTP && (!MathIsValidNumber(rawTP) || rawTP <= 0.0))
        {
         outResult.rejectReason = "Take Profit must be strictly positive";
         return false;
        }

      double normSL = P4NormalizePriceToSpec(rawSL, tickSize, digits);
      double normTP = (rawTP > 0.0) ? P4NormalizePriceToSpec(rawTP, tickSize, digits) : 0.0;

      if(normSL <= 0.0)
        {
         outResult.rejectReason = "Normalized Stop Loss <= 0";
         return false;
        }
      if(requireTP && normTP <= 0.0)
        {
         outResult.rejectReason = "Normalized Take Profit <= 0";
         return false;
        }

      double minStopDist = MathMax(0.0, (double)stopsLevelPoints * point);
      double freezeDist  = MathMax(0.0, (double)freezeLevelPoints * point);
      double reqDist     = MathMax(minStopDist, tickSize);
      double tol         = point * 0.1;

      outResult.normalizedSL         = normSL;
      outResult.normalizedTP         = normTP;
      outResult.minStopDistancePrice = minStopDist;
      outResult.freezeDistancePrice  = freezeDist;

      //--- Check MT5 Market Execution SL/TP rules:
      //--- BUY position closes at Bid => SL < Bid, TP > Bid
      //--- SELL position closes at Ask => SL > Ask, TP < Ask
      if(direction == SIGNAL_BUY)
        {
         double slDist = bid - normSL;
         double tpDist = (normTP > 0.0) ? (normTP - bid) : reqDist;
         outResult.slDistanceFromMarket = slDist;
         outResult.tpDistanceFromMarket = (normTP > 0.0) ? (normTP - bid) : 0.0;

         if(slDist <= tol)
           {
            outResult.rejectReason = "BUY SL (" + DoubleToString(normSL, digits) +
                                     ") must be strictly below Bid (" + DoubleToString(bid, digits) + ")";
            return false;
           }
         if(slDist + tol < minStopDist)
           {
            outResult.rejectReason = "BUY SL too close to Bid (dist=" + DoubleToString(slDist, digits) +
                                     " < STOPS_LEVEL=" + DoubleToString(minStopDist, digits) + ")";
            return false;
           }
         if(freezeDist > 0.0 && slDist + tol < freezeDist)
           {
            outResult.rejectReason = "BUY SL inside broker FREEZE_LEVEL (" + DoubleToString(freezeDist, digits) + ")";
            return false;
           }

         if(normTP > 0.0)
           {
            if(tpDist <= tol)
              {
               outResult.rejectReason = "BUY TP (" + DoubleToString(normTP, digits) +
                                        ") must be strictly above Bid (" + DoubleToString(bid, digits) + ")";
               return false;
              }
            if(tpDist + tol < minStopDist)
              {
               outResult.rejectReason = "BUY TP too close to Bid (dist=" + DoubleToString(tpDist, digits) +
                                        " < STOPS_LEVEL=" + DoubleToString(minStopDist, digits) + ")";
               return false;
              }
            if(freezeDist > 0.0 && tpDist + tol < freezeDist)
              {
               outResult.rejectReason = "BUY TP inside broker FREEZE_LEVEL (" + DoubleToString(freezeDist, digits) + ")";
               return false;
              }
           }
        }
      else // SIGNAL_SELL
        {
         double slDist = normSL - ask;
         double tpDist = (normTP > 0.0) ? (ask - normTP) : reqDist;
         outResult.slDistanceFromMarket = slDist;
         outResult.tpDistanceFromMarket = (normTP > 0.0) ? (ask - normTP) : 0.0;

         if(slDist <= tol)
           {
            outResult.rejectReason = "SELL SL (" + DoubleToString(normSL, digits) +
                                     ") must be strictly above Ask (" + DoubleToString(ask, digits) + ")";
            return false;
           }
         if(slDist + tol < minStopDist)
           {
            outResult.rejectReason = "SELL SL too close to Ask (dist=" + DoubleToString(slDist, digits) +
                                     " < STOPS_LEVEL=" + DoubleToString(minStopDist, digits) + ")";
            return false;
           }
         if(freezeDist > 0.0 && slDist + tol < freezeDist)
           {
            outResult.rejectReason = "SELL SL inside broker FREEZE_LEVEL (" + DoubleToString(freezeDist, digits) + ")";
            return false;
           }

         if(normTP > 0.0)
           {
            if(tpDist <= tol)
              {
               outResult.rejectReason = "SELL TP (" + DoubleToString(normTP, digits) +
                                        ") must be strictly below Ask (" + DoubleToString(ask, digits) + ")";
               return false;
              }
            if(tpDist + tol < minStopDist)
              {
               outResult.rejectReason = "SELL TP too close to Ask (dist=" + DoubleToString(tpDist, digits) +
                                        " < STOPS_LEVEL=" + DoubleToString(minStopDist, digits) + ")";
               return false;
              }
            if(freezeDist > 0.0 && tpDist + tol < freezeDist)
              {
               outResult.rejectReason = "SELL TP inside broker FREEZE_LEVEL (" + DoubleToString(freezeDist, digits) + ")";
               return false;
              }
           }
        }

      outResult.approved = true;
      return true;
     }

   //--- Validate using live MT5 symbol properties
   static bool ValidateLive(const string symbol,
                            const ENUM_SIGNAL_DIRECTION direction,
                            const double rawSL,
                            const double rawTP,
                            const bool requireTP,
                            SStopValidationResult &outResult)
     {
      double bid   = SymbolInfoDouble(symbol, SYMBOL_BID);
      double ask   = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      double tick  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      int digits   = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      long stops   = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      long freeze  = SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);

      if(tick <= 0.0) tick = point;

      return ValidateAgainstSpec(direction,
                                 bid,
                                 ask,
                                 rawSL,
                                 rawTP,
                                 point,
                                 tick,
                                 digits,
                                 stops,
                                 freeze,
                                 requireTP,
                                 outResult);
     }
  };

#endif // __P4_STOP_LEVEL_VALIDATOR_MQH__
//+------------------------------------------------------------------+
