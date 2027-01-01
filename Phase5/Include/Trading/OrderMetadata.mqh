//+------------------------------------------------------------------+
//|                                                OrderMetadata.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Independent MagicNumber namespaces & structured order comments |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_ORDER_METADATA_MQH__
#define __P4_ORDER_METADATA_MQH__

//--- Strict non-overlapping MagicNumber namespaces per independent EA
#define P4_MAGIC_EMA50_DEFAULT       410000
#define P4_MAGIC_SCALPING_DEFAULT    420000
#define P4_MAGIC_VWAP9EMA_DEFAULT    430000

//--- Managed range scanned by cross-EA shared portfolio risk monitor
#define P4_MANAGED_MAGIC_MIN         410000
#define P4_MANAGED_MAGIC_MAX         439999

//+------------------------------------------------------------------+
bool IsManagedMagicNumber(const long magic)
  {
   return (magic >= P4_MANAGED_MAGIC_MIN && magic <= P4_MANAGED_MAGIC_MAX);
  }

//+------------------------------------------------------------------+
bool IsMagicWithinRange(const long magic, const long ownMagic)
  {
   return (magic == ownMagic);
  }

//+------------------------------------------------------------------+
string StrategyTagFromMagic(const long magic)
  {
   if(magic >= 410000 && magic < 420000) return "EMA50";
   if(magic >= 420000 && magic < 430000) return "QUICK_SCALP";
   if(magic >= 430000 && magic <= 439999) return "VWAP9EMA";
   return "EXTERNAL";
  }

//+------------------------------------------------------------------+
//| Build structured MT5-safe order comment (<= 31 chars)            |
//| Example: groupPrefix="G", groupId=123, tradeIndex=0 -> "G123_T1" |
//+------------------------------------------------------------------+
string BuildGroupOrderComment(const string groupPrefix,
                              const long groupId,
                              const int tradeIndexZeroBased)
  {
   string prefix = (groupPrefix == "") ? "G" : groupPrefix;
   string comment = prefix + IntegerToString(groupId) + "_T" + IntegerToString(tradeIndexZeroBased + 1);
   if(StringLen(comment) > 31)
      comment = StringSubstr(comment, 0, 31);
   return comment;
  }

//+------------------------------------------------------------------+
//| Parse structured comment "G123_T1" or "B45_T2"                   |
//+------------------------------------------------------------------+
bool ParseGroupOrderComment(const string comment,
                            string &outPrefix,
                            long &outGroupId,
                            int &outTradeIndexZeroBased)
  {
   outPrefix              = "";
   outGroupId             = 0;
   outTradeIndexZeroBased = -1;

   int usPos = StringFind(comment, "_T");
   if(usPos <= 1)
      return false;

   string left  = StringSubstr(comment, 0, usPos);
   string right = StringSubstr(comment, usPos + 2);
   if(StringLen(right) <= 0)
      return false;

   int splitIdx = -1;
   int leftLen  = StringLen(left);
   for(int i = 0; i < leftLen; i++)
     {
      ushort ch = StringGetCharacter(left, i);
      if(ch >= '0' && ch <= '9')
        {
         splitIdx = i;
         break;
        }
     }

   if(splitIdx <= 0)
      return false;

   outPrefix = StringSubstr(left, 0, splitIdx);
   string idStr = StringSubstr(left, splitIdx);
   long gid = StringToInteger(idStr);
   int tNum = (int)StringToInteger(right);

   if(gid <= 0 || tNum <= 0)
      return false;

   outGroupId             = gid;
   outTradeIndexZeroBased = tNum - 1;
   return true;
  }

#endif // __P4_ORDER_METADATA_MQH__
//+------------------------------------------------------------------+
