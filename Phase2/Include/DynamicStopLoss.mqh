//+------------------------------------------------------------------+
//|                                              DynamicStopLoss.mqh |
//|                        XAUUSD EMA50 Algorithmic Trading - Phase 1|
//|   Dynamic candle-range buffer Stop Loss & 1:3 Take Profit logic  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD EMA50 Paper Trading System"
#property strict

#ifndef __DYNAMIC_STOP_LOSS_MQH__
#define __DYNAMIC_STOP_LOSS_MQH__

#include "CrossoverSignal.mqh"

//+------------------------------------------------------------------+
//| Stop Loss calculation mode                                       |
//+------------------------------------------------------------------+
enum ENUM_SL_MODE
  {
   SL_FIXED_PRICE_DISTANCE  = 0, // Fixed price distance from entry (e.g. $1.00 SL / $3.00 TP)
   SL_DYNAMIC_CANDLE_BUFFER = 1  // Crossover candle High/Low +/- % of candle range
  };

//+------------------------------------------------------------------+
//| Trade levels calculation output                                  |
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
//| Normalize a price to the broker symbol's tick size and digits    |
//+------------------------------------------------------------------+
double NormalizePriceToTick(const string symbol, const double price)
  {
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   int    digits   = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

   if(tickSize > 0.0)
     {
      double steps = MathRound(price / tickSize);
      return NormalizeDouble(steps * tickSize, digits);
     }
   return NormalizeDouble(price, digits);
  }

//+------------------------------------------------------------------+
//| Independent reusable function: calculate dynamic SL buffer       |
//| Buffer = (CandleHigh - CandleLow) * (BufferPercent / 100.0)      |
//+------------------------------------------------------------------+
double CalculateDynamicBuffer(const string symbol,
                              const double candleHigh,
                              const double candleLow,
                              const double bufferPercent)
  {
   if(!MathIsValidNumber(candleHigh) || !MathIsValidNumber(candleLow) || !MathIsValidNumber(bufferPercent))
      return 0.0;

   if(candleHigh <= candleLow || bufferPercent <= 0.0)
      return 0.0;

   double candleRange = candleHigh - candleLow;
   double rawBuffer   = candleRange * (bufferPercent / 100.0);
   if(rawBuffer <= 0.0 || !MathIsValidNumber(rawBuffer))
      return 0.0;

   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   int    digits   = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

   if(tickSize > 0.0)
     {
      double normalized = NormalizeDouble(MathRound(rawBuffer / tickSize) * tickSize, digits);
      //--- Ensure unusually small candles never collapse a positive buffer to zero
      if(normalized < tickSize)
         normalized = NormalizeDouble(tickSize, digits);
      return normalized;
     }

   return NormalizeDouble(rawBuffer, digits);
  }

//+------------------------------------------------------------------+
//| Calculate structural SL from crossover candle and buffer         |
//+------------------------------------------------------------------+
double CalculateStructuralStopLoss(const string symbol,
                                   const ENUM_SIGNAL_DIRECTION direction,
                                   const double crossoverHigh,
                                   const double crossoverLow,
                                   const double dynamicBuffer)
  {
   if(direction == SIGNAL_BUY)
      return NormalizePriceToTick(symbol, crossoverLow - dynamicBuffer);

   if(direction == SIGNAL_SELL)
      return NormalizePriceToTick(symbol, crossoverHigh + dynamicBuffer);

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Calculate Take Profit from entry price, SL, and R:R ratio        |
//+------------------------------------------------------------------+
double CalculateTakeProfit(const string symbol,
                           const ENUM_SIGNAL_DIRECTION direction,
                           const double entryPrice,
                           const double stopLoss,
                           const double riskRewardRatio)
  {
   if(direction == SIGNAL_BUY)
     {
      double risk = entryPrice - stopLoss;
      if(risk <= 0.0) return 0.0;
      return NormalizePriceToTick(symbol, entryPrice + (riskRewardRatio * risk));
     }

   if(direction == SIGNAL_SELL)
     {
      double risk = stopLoss - entryPrice;
      if(risk <= 0.0) return 0.0;
      return NormalizePriceToTick(symbol, entryPrice - (riskRewardRatio * risk));
     }

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Compute and validate SL, TP, and buffer for a simulated trade    |
//+------------------------------------------------------------------+
bool BuildAndValidateTradeLevels(const string symbol,
                                 const ENUM_SIGNAL_DIRECTION direction,
                                 const double entryPrice,
                                 const double crossoverHigh,
                                 const double crossoverLow,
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
      outLevels.rejectReason = "Invalid market entry price";
      return false;
     }

   if(!MathIsValidNumber(crossoverHigh) || !MathIsValidNumber(crossoverLow) ||
      crossoverHigh <= 0.0 || crossoverLow <= 0.0 || crossoverHigh <= crossoverLow)
     {
      outLevels.rejectReason = "Crossover candle has zero or invalid range";
      return false;
     }

   if(!MathIsValidNumber(bufferPercent) || bufferPercent <= 0.0)
     {
      outLevels.rejectReason = "DynamicBufferPercent must be positive";
      return false;
     }

   if(!MathIsValidNumber(riskRewardRatio) || riskRewardRatio <= 0.0)
     {
      outLevels.rejectReason = "RiskRewardRatio must be positive";
      return false;
     }

   double buffer = CalculateDynamicBuffer(symbol, crossoverHigh, crossoverLow, bufferPercent);
   if(buffer <= 0.0 || !MathIsValidNumber(buffer))
     {
      outLevels.rejectReason = "Calculated dynamic buffer is non-positive";
      return false;
     }

   double normEntry = NormalizePriceToTick(symbol, entryPrice);
   double sl        = CalculateStructuralStopLoss(symbol, direction, crossoverHigh, crossoverLow, buffer);

   if(!MathIsValidNumber(sl) || sl <= 0.0)
     {
      outLevels.rejectReason = "Calculated Stop Loss is non-positive";
      return false;
     }

   double point     = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   long   stopsLvl  = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist   = MathMax(tickSize, (double)stopsLvl * point);
   if(minDist <= 0.0)
      minDist = point;

   //--- Validate SL positioning relative to crossover candle and simulated entry price
   if(direction == SIGNAL_BUY)
     {
      if(sl >= crossoverLow)
        {
         outLevels.rejectReason = "BUY SL not strictly below crossover candle low";
         return false;
        }
      if(normEntry <= sl)
        {
         outLevels.rejectReason = "BUY entry price is at or below calculated SL";
         return false;
        }
     }
   else
     {
      if(sl <= crossoverHigh)
        {
         outLevels.rejectReason = "SELL SL not strictly above crossover candle high";
         return false;
        }
      if(normEntry >= sl)
        {
         outLevels.rejectReason = "SELL entry price is at or above calculated SL";
         return false;
        }
     }

   double riskDist = MathAbs(normEntry - sl);
   if(riskDist < minDist || riskDist <= 0.0)
     {
      outLevels.rejectReason = "Stop distance below minimum symbol stop level";
      return false;
     }

   double tp = CalculateTakeProfit(symbol, direction, normEntry, sl, riskRewardRatio);
   if(!MathIsValidNumber(tp) || tp <= 0.0)
     {
      outLevels.rejectReason = "Calculated Take Profit is non-positive";
      return false;
     }

   if(direction == SIGNAL_BUY && tp <= normEntry)
     {
      outLevels.rejectReason = "BUY TP is not above entry price";
      return false;
     }

   if(direction == SIGNAL_SELL && tp >= normEntry)
     {
      outLevels.rejectReason = "SELL TP is not below entry price";
      return false;
     }

   double rewardDist = MathAbs(tp - normEntry);
   if(rewardDist < minDist || rewardDist <= 0.0)
     {
      outLevels.rejectReason = "Take Profit distance below minimum symbol stop level";
      return false;
     }

   outLevels.isValid        = true;
   outLevels.dynamicBuffer  = buffer;
   outLevels.stopLoss       = sl;
   outLevels.takeProfit     = tp;
   outLevels.riskDistance   = riskDist;
   outLevels.rewardDistance = rewardDist;
   return true;
  }

//+------------------------------------------------------------------+
//| Compute and validate fixed-price-distance SL and R:R TP          |
//| (e.g. $1.00 price SL -> 0.01 lot=$1/$3, 1.00 lot=$100/$300)      |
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

   if(!MathIsValidNumber(entryPrice) || entryPrice <= 0.0)
     {
      outLevels.rejectReason = "Invalid market entry price";
      return false;
     }

   if(!MathIsValidNumber(fixedSLDistancePrice) || fixedSLDistancePrice <= 0.0)
     {
      outLevels.rejectReason = "FixedSLPriceDistance must be positive";
      return false;
     }

   if(!MathIsValidNumber(riskRewardRatio) || riskRewardRatio <= 0.0)
     {
      outLevels.rejectReason = "RiskRewardRatio must be positive";
      return false;
     }

   double point     = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   long   stopsLvl  = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist   = MathMax(tickSize, (double)stopsLvl * point);
   if(minDist <= 0.0)
      minDist = point;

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
   if(riskDist < minDist || riskDist <= 0.0)
     {
      outLevels.rejectReason = "Stop distance below minimum symbol stop level";
      return false;
     }

   double tp = CalculateTakeProfit(symbol, direction, normEntry, sl, riskRewardRatio);
   if(!MathIsValidNumber(tp) || tp <= 0.0)
     {
      outLevels.rejectReason = "Calculated Take Profit is non-positive";
      return false;
     }

   double rewardDist = MathAbs(tp - normEntry);
   if(rewardDist < minDist || rewardDist <= 0.0)
     {
      outLevels.rejectReason = "Take Profit distance below minimum symbol stop level";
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

#endif // __DYNAMIC_STOP_LOSS_MQH__
//+------------------------------------------------------------------+
