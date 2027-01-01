//+------------------------------------------------------------------+
//|                                           AccountSafetyGuard.mqh |
//|                     XAUUSD Multi-EA Execution Core - Phase 4.2   |
//|   Mandatory Hedge-mode, trade-mode & real-account execution lock |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 4"
#property strict

#ifndef __P4_ACCOUNT_SAFETY_GUARD_MQH__
#define __P4_ACCOUNT_SAFETY_GUARD_MQH__

#include "..\Execution\ExecutionTypes.mqh"

//+------------------------------------------------------------------+
struct SAccountSafetyResult
  {
   bool     approved;
   bool     isHedgeAccount;
   bool     isDemoAccount;
   bool     isRealAccount;
   long     marginMode;
   long     tradeMode;
   bool     terminalTradeAllowed;
   bool     accountTradeAllowed;
   bool     mqlTradeAllowed;
   long     symbolTradeMode;
   string   rejectReason;
  };

//+------------------------------------------------------------------+
void ResetAccountSafetyResult(SAccountSafetyResult &r)
  {
   r.approved             = false;
   r.isHedgeAccount       = false;
   r.isDemoAccount        = false;
   r.isRealAccount        = false;
   r.marginMode           = 0;
   r.tradeMode            = 0;
   r.terminalTradeAllowed = false;
   r.accountTradeAllowed  = false;
   r.mqlTradeAllowed      = false;
   r.symbolTradeMode      = 0;
   r.rejectReason         = "";
  }

//+------------------------------------------------------------------+
string MarginModeToString(const long mode)
  {
   if(mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING) return "RETAIL_HEDGING";
   if(mode == ACCOUNT_MARGIN_MODE_RETAIL_NETTING) return "RETAIL_NETTING";
   if(mode == ACCOUNT_MARGIN_MODE_EXCHANGE)       return "EXCHANGE";
   return "UNKNOWN(" + IntegerToString(mode) + ")";
  }

//+------------------------------------------------------------------+
string AccountTradeModeToString(const long mode)
  {
   if(mode == ACCOUNT_TRADE_MODE_DEMO)    return "DEMO";
   if(mode == ACCOUNT_TRADE_MODE_CONTEST) return "CONTEST";
   if(mode == ACCOUNT_TRADE_MODE_REAL)    return "REAL";
   return "UNKNOWN(" + IntegerToString(mode) + ")";
  }

//+------------------------------------------------------------------+
class CAccountSafetyGuard
  {
public:
   //--- Deterministic policy evaluator (usable by live checks AND unit tests)
   static bool EvaluatePolicy(const ENUM_EXECUTION_MODE executionMode,
                              const bool allowRealAccountExecution,
                              const long marginMode,
                              const long tradeMode,
                              const bool terminalTradeAllowed,
                              const bool accountTradeAllowed,
                              const bool mqlTradeAllowed,
                              const bool symbolExistsAndSelected,
                              const long symbolTradeMode,
                              SAccountSafetyResult &outResult,
                              const bool requireDemoOnly = false)
     {
      ResetAccountSafetyResult(outResult);
      outResult.marginMode           = marginMode;
      outResult.tradeMode            = tradeMode;
      outResult.isHedgeAccount       = (marginMode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
      outResult.isDemoAccount        = (tradeMode == ACCOUNT_TRADE_MODE_DEMO);
      outResult.isRealAccount        = (tradeMode == ACCOUNT_TRADE_MODE_REAL);
      outResult.terminalTradeAllowed = terminalTradeAllowed;
      outResult.accountTradeAllowed  = accountTradeAllowed;
      outResult.mqlTradeAllowed      = mqlTradeAllowed;
      outResult.symbolTradeMode      = symbolTradeMode;

      //--- Paper mode never sends broker orders; allowed regardless of account mode
      if(executionMode == EXEC_PAPER_TRADING)
        {
         outResult.approved = true;
         return true;
        }

      //--- Broker order mode checks (EXEC_BROKER_ORDERS)
      if(marginMode != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
        {
         outResult.rejectReason = "Account margin mode is " + MarginModeToString(marginMode) +
                                  "; Phase 5 broker execution requires Hedge account (RETAIL_HEDGING)";
         return false;
        }

      if(requireDemoOnly && tradeMode != ACCOUNT_TRADE_MODE_DEMO)
        {
         outResult.rejectReason = "Phase 5 Demo-Only lock active: Account trade mode (" +
                                  AccountTradeModeToString(tradeMode) + ") rejected";
         return false;
        }

      if(tradeMode == ACCOUNT_TRADE_MODE_REAL && !allowRealAccountExecution)
        {
         outResult.rejectReason = "REAL account execution blocked: AllowRealAccountExecution=false";
         return false;
        }

      if(tradeMode != ACCOUNT_TRADE_MODE_DEMO &&
         tradeMode != ACCOUNT_TRADE_MODE_REAL)
        {
         //--- Reject contest or unknown account modes for safety unless explicitly demo/approved real
         outResult.rejectReason = "Unsupported account trade mode (" + AccountTradeModeToString(tradeMode) +
                                  ") for broker execution";
         return false;
        }

      if(!terminalTradeAllowed)
        {
         outResult.rejectReason = "AutoTrading disabled in MT5 Terminal (TERMINAL_TRADE_ALLOWED=false)";
         return false;
        }

      if(!accountTradeAllowed)
        {
         outResult.rejectReason = "Trading disabled for account (ACCOUNT_TRADE_ALLOWED=false)";
         return false;
        }

      if(!mqlTradeAllowed)
        {
         outResult.rejectReason = "Algo trading disabled for this EA instance (MQL_TRADE_ALLOWED=false)";
         return false;
        }

      if(!symbolExistsAndSelected)
        {
         outResult.rejectReason = "Trading symbol unavailable or cannot be selected in Market Watch";
         return false;
        }

      if(symbolTradeMode != SYMBOL_TRADE_MODE_FULL)
        {
         outResult.rejectReason = "Symbol trade mode is restricted (" + IntegerToString(symbolTradeMode) +
                                  "); SYMBOL_TRADE_MODE_FULL required";
         return false;
        }

      outResult.approved = true;
      return true;
     }

   //--- Live terminal + symbol safety query
   static bool ValidateLiveEnvironment(const string symbol,
                                       const ENUM_EXECUTION_MODE executionMode,
                                       const bool allowRealAccountExecution,
                                       SAccountSafetyResult &outResult,
                                       const bool requireDemoOnly = false)
     {
      long marginMode      = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
      long tradeMode       = AccountInfoInteger(ACCOUNT_TRADE_MODE);
      bool termAllowed     = (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) != 0);
      bool acctAllowed     = (AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) != 0);
      bool mqlAllowed      = (MQLInfoInteger(MQL_TRADE_ALLOWED) != 0);

      bool symSelected     = SymbolSelect(symbol, true);
      long symTradeMode    = SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);

      return EvaluatePolicy(executionMode,
                            allowRealAccountExecution,
                            marginMode,
                            tradeMode,
                            termAllowed,
                            acctAllowed,
                            mqlAllowed,
                            symSelected,
                            symTradeMode,
                            outResult,
                            requireDemoOnly);
     }
  };

#endif // __P4_ACCOUNT_SAFETY_GUARD_MQH__
//+------------------------------------------------------------------+
