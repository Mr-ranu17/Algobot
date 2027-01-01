//+------------------------------------------------------------------+
//|                                              DynamicStopLoss.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 3|
//|    Structural candle-range SL buffer & 1:3 Risk/Reward calculation |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System - Phase 3"
#property strict

#ifndef __P3_DYNAMIC_STOP_LOSS_MQH__
#define __P3_DYNAMIC_STOP_LOSS_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
enum ENUM_SL_MODE
  {
   SL_FIXED_PRICE_DISTANCE  = 0, // Fixed price distance SL from actual entry
   SL_DYNAMIC_CANDLE_BUFFER = 1  // Crossover candle High/Low + % range buffer
  };

//+------------------------------------------------------------------+
struct STradeLevels
  {
   bool     isValid;
   double   dynamicBuffer;
   double   stopLoss;
   double   takeProfit;
   double   riskDistance;
   double   rewardDistance;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
double NormalizePriceToTick(const string symbol, const double price)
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
double CalculateDynamicBuffer(const string symbol,
                              const double candleHigh,
                              const double candleLow,
                              const double bufferPercent)
  {
   if(!MathIsValidNumber(candleHigh) || !MathIsValidNumber(candleLow) ||
      !MathIsValidNumber(bufferPercent) || candleHigh <= candleLow || bufferPercent <= 0.0)
      return 0.0;

   double candleRange = candleHigh - candleLow;
   double rawBuffer   = candleRange * (bufferPercent / 100.0);

   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double point    = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double minStep  = (tickSize > 0.0) ? tickSize : point;

   double normBuffer = NormalizePriceToTick(symbol, rawBuffer);
   if(normBuffer <= 0.0 && minStep > 0.0)
      normBuffer = NormalizePriceToTick(symbol, minStep);

   return normBuffer;
  }

//+------------------------------------------------------------------+
double CalculateStructuralStopLoss(const string symbol,
                                   const ENUM_SIGNAL_DIRECTION direction,
                                   const double candleHigh,
                                   const double candleLow,
                                   const double dynamicBuffer)
  {
   if(dynamicBuffer <= 0.0 || candleHigh <= candleLow)
      return 0.0;

   double rawSL = 0.0;
   if(direction == SIGNAL_BUY)
      rawSL = candleLow - dynamicBuffer;
   else if(direction == SIGNAL_SELL)
      rawSL = candleHigh + dynamicBuffer;
   else
      return 0.0;

   if(!MathIsValidNumber(rawSL) || rawSL <= 0.0)
      return 0.0;

   return NormalizePriceToTick(symbol, rawSL);
  }

//+------------------------------------------------------------------+
double CalculateTakeProfit(const string symbol,
                           const ENUM_SIGNAL_DIRECTION direction,
                           const double entryPrice,
                           const double stopLoss,
                           const double riskRewardRatio)
  {
   if(!MathIsValidNumber(entryPrice) || !MathIsValidNumber(stopLoss) ||
      !MathIsValidNumber(riskRewardRatio) || entryPrice <= 0.0 || stopLoss <= 0.0 || riskRewardRatio <= 0.0)
      return 0.0;

   double riskDistance = 0.0;
   double rawTP        = 0.0;

   if(direction == SIGNAL_BUY)
     {
      riskDistance = entryPrice - stopLoss;
      if(riskDistance <= 0.0) return 0.0;
      rawTP = entryPrice + (riskRewardRatio * riskDistance);
     }
   else if(direction == SIGNAL_SELL)
     {
      riskDistance = stopLoss - entryPrice;
      if(riskDistance <= 0.0) return 0.0;
      rawTP = entryPrice - (riskRewardRatio * riskDistance);
     }
   else
      return 0.0;

   if(!MathIsValidNumber(rawTP) || rawTP <= 0.0)
      return 0.0;

   return NormalizePriceToTick(symbol, rawTP);
  }

//+------------------------------------------------------------------+
bool BuildAndValidateTradeLevels(const string symbol,
                                 const ENUM_SIGNAL_DIRECTION direction,
                                 const double entryPrice,
                                 const double candleHigh,
                                 const double candleLow,
                                 const double bufferPercent,
                                 const double riskRewardRatio,
                                 STradeLevels &outLevels)
  {
   outLevels.isValid        = false;
   outLevels.dynamicBuffer  = 0.0;
   outLevels.stopLoss       = 0.0;
   outLevels.takeProfit     = 0.0;
   outLevels.riskDistance   = 0.0;
   outLevels.rewardDistance = 0.0;
   outLevels.rejectReason   = "";

   if(direction != SIGNAL_BUY && direction != SIGNAL_SELL)
     {
      outLevels.rejectReason = "Invalid signal direction for level calculation";
      return false;
     }

   if(!MathIsValidNumber(entryPrice) || entryPrice <= 0.0)
     {
      outLevels.rejectReason = "Invalid entry price";
      return false;
     }

   if(!MathIsValidNumber(candleHigh) || !MathIsValidNumber(candleLow) || candleHigh <= candleLow)
     {
      outLevels.rejectReason = "Zero-range or invalid crossover candle high/low";
      return false;
     }

   double point    = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   long   stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = MathMax(tickSize, (double)stopsLvl * point);
   if(minDist <= 0.0) minDist = point;

   double buf = CalculateDynamicBuffer(symbol, candleHigh, candleLow, bufferPercent);
   if(buf <= 0.0)
     {
      outLevels.rejectReason = "Dynamic stop buffer <= 0";
      return false;
     }

   double normEntry = NormalizePriceToTick(symbol, entryPrice);
   double sl        = CalculateStructuralStopLoss(symbol, direction, candleHigh, candleLow, buf);
   if(sl <= 0.0)
     {
      outLevels.rejectReason = "Calculated Stop Loss is non-positive or invalid";
      return false;
     }

   if(direction == SIGNAL_BUY && sl >= normEntry)
     {
      outLevels.rejectReason = "BUY SL must lie strictly below entry";
      return false;
     }
   if(direction == SIGNAL_SELL && sl <= normEntry)
     {
      outLevels.rejectReason = "SELL SL must lie strictly above entry";
      return false;
     }

   double riskDist = MathAbs(normEntry - sl);
   if(riskDist < minDist)
     {
      outLevels.rejectReason = "Stop distance below broker minimum stops level";
      return false;
     }

   double tp = CalculateTakeProfit(symbol, direction, normEntry, sl, riskRewardRatio);
   if(tp <= 0.0)
     {
      outLevels.rejectReason = "Calculated Take Profit is non-positive or invalid";
      return false;
     }

   if(direction == SIGNAL_BUY && tp <= normEntry)
     {
      outLevels.rejectReason = "BUY TP must lie strictly above entry";
      return false;
     }
   if(direction == SIGNAL_SELL && tp >= normEntry)
     {
      outLevels.rejectReason = "SELL TP must lie strictly below entry";
      return false;
     }

   double rewardDist = MathAbs(tp - normEntry);
   if(rewardDist < minDist)
     {
      outLevels.rejectReason = "Take Profit distance below broker minimum stops level";
      return false;
     }

   outLevels.isValid        = true;
   outLevels.dynamicBuffer  = buf;
   outLevels.stopLoss       = sl;
   outLevels.takeProfit     = tp;
   outLevels.riskDistance   = riskDist;
   outLevels.rewardDistance = rewardDist;
   return true;
  }

//+------------------------------------------------------------------+
bool BuildAndValidateFixedPriceLevels(const string symbol,
                                      const ENUM_SIGNAL_DIRECTION direction,
                                      const double entryPrice,
                                      const double fixedSLDistancePrice,
                                      const double riskRewardRatio,
                                      STradeLevels &outLevels)
  {
   outLevels.isValid        = false;
   outLevels.dynamicBuffer  = 0.0;
   outLevels.stopLoss       = 0.0;
   outLevels.takeProfit     = 0.0;
   outLevels.riskDistance   = 0.0;
   outLevels.rewardDistance = 0.0;
   outLevels.rejectReason   = "";

   if(direction != SIGNAL_BUY && direction != SIGNAL_SELL)
     {
      outLevels.rejectReason = "Invalid signal direction for level calculation";
      return false;
     }

   if(!MathIsValidNumber(entryPrice) || entryPrice <= 0.0 ||
      !MathIsValidNumber(fixedSLDistancePrice) || fixedSLDistancePrice <= 0.0 ||
      !MathIsValidNumber(riskRewardRatio) || riskRewardRatio <= 0.0)
     {
      outLevels.rejectReason = "Invalid entry price, FixedSLPriceDistance, or RiskRewardRatio";
      return false;
     }

   double point    = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   long   stopsLvl = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = MathMax(tickSize, (double)stopsLvl * point);
   if(minDist <= 0.0) minDist = point;

   double normEntry = NormalizePriceToTick(symbol, entryPrice);
   double normDist  = NormalizePriceToTick(symbol, fixedSLDistancePrice);
   if(normDist < minDist)
     {
      outLevels.rejectReason = "FixedSLPriceDistance below minimum symbol stop level";
      return false;
     }

   double sl = (direction == SIGNAL_BUY)
               ? NormalizePriceToTick(symbol, normEntry - normDist)
               : NormalizePriceToTick(symbol, normEntry + normDist);

   if(!MathIsValidNumber(sl) || sl <= 0.0)
     {
      outLevels.rejectReason = "Calculated Stop Loss is non-positive";
      return false;
     }

   double riskDist = MathAbs(normEntry - sl);
   double tp       = CalculateTakeProfit(symbol, direction, normEntry, sl, riskRewardRatio);
   if(!MathIsValidNumber(tp) || tp <= 0.0)
     {
      outLevels.rejectReason = "Calculated Take Profit is non-positive";
      return false;
     }

   double rewardDist = MathAbs(tp - normEntry);
   if(riskDist < minDist || rewardDist < minDist)
     {
      outLevels.rejectReason = "SL or TP distance below minimum symbol stop level";
      return false;
     }

   outLevels.isValid        = true;
   outLevels.dynamicBuffer  = 0.0;
   outLevels.stopLoss       = sl;
   outLevels.takeProfit     = tp;
   outLevels.riskDistance   = riskDist;
   outLevels.rewardDistance = rewardDist;
   return true;
  }

#endif // __P3_DYNAMIC_STOP_LOSS_MQH__
//+------------------------------------------------------------------+
