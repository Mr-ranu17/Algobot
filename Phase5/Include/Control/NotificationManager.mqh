//+------------------------------------------------------------------+
//|                                          NotificationManager.mqh |
//|                     XAUUSD Multi-EA Architecture - Phase 5B      |
//|   Native MT5 Mobile Push Notification Alerts (SendNotification)  |
//+------------------------------------------------------------------+
#property copyright "XAUUSD Multi-EA Architecture - Phase 5B"
#property strict

#ifndef __P5_NOTIFICATION_MANAGER_MQH__
#define __P5_NOTIFICATION_MANAGER_MQH__

//+------------------------------------------------------------------+
class CNotificationManager
  {
private:
   string   m_eaTag;
   long     m_magicNumber;
   bool     m_enabled;
   bool     m_isTester;
   datetime m_lastPushTime;
   int      m_minIntervalSec;
   int      m_sentCount;
   int      m_suppressedCount;
   string   m_lastFormattedMsg;

public:
            CNotificationManager(void);

   void     Init(const string eaTag,
                 const long magicNumber,
                 const bool enabled,
                 const bool isTester,
                 const int minIntervalSec = 2);

   void     SetEnabled(const bool enabled) { m_enabled = enabled; }
   bool     IsEnabled(void) const { return m_enabled; }
   int      GetSentCount(void) const { return m_sentCount; }
   int      GetSuppressedCount(void) const { return m_suppressedCount; }
   string   GetLastMessage(void) const { return m_lastFormattedMsg; }

   string   FormatAlertText(const string category, const string details) const;
   bool     SendAlert(const string category, const string details, const bool critical = false);
  };

//+------------------------------------------------------------------+
CNotificationManager::CNotificationManager(void)
   : m_eaTag("EA"),
     m_magicNumber(0),
     m_enabled(true),
     m_isTester(false),
     m_lastPushTime(0),
     m_minIntervalSec(2),
     m_sentCount(0),
     m_suppressedCount(0),
     m_lastFormattedMsg("")
  {
  }

//+------------------------------------------------------------------+
void CNotificationManager::Init(const string eaTag,
                                const long magicNumber,
                                const bool enabled,
                                const bool isTester,
                                const int minIntervalSec)
  {
   m_eaTag          = (eaTag == "") ? "EA" : eaTag;
   m_magicNumber    = magicNumber;
   m_enabled        = enabled;
   m_isTester       = isTester;
   m_lastPushTime   = 0;
   m_minIntervalSec = MathMax(0, minIntervalSec);
   m_sentCount      = 0;
   m_suppressedCount = 0;
   m_lastFormattedMsg = "";
  }

//+------------------------------------------------------------------+
string CNotificationManager::FormatAlertText(const string category, const string details) const
  {
   string msg = "[" + m_eaTag + " #" + IntegerToString(m_magicNumber) + "][" + category + "] " + details;
   if(StringLen(msg) > 250)
      msg = StringSubstr(msg, 0, 247) + "...";
   return msg;
  }

//+------------------------------------------------------------------+
bool CNotificationManager::SendAlert(const string category, const string details, const bool critical)
  {
   m_lastFormattedMsg = FormatAlertText(category, details);
   if(!m_enabled)
     {
      m_suppressedCount++;
      return false;
     }

   datetime now = TimeCurrent();
   if(now <= 0) now = TimeLocal();

   if(!critical && m_minIntervalSec > 0 && m_lastPushTime > 0 && (now - m_lastPushTime) < m_minIntervalSec)
     {
      m_suppressedCount++;
      return false;
     }

   m_lastPushTime = now;

   if(m_isTester)
     {
      //--- Do not emit phone spam during backtests; track simulated send count cleanly
      m_sentCount++;
      return true;
     }

   if(TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED) == 0)
     {
      m_suppressedCount++;
      return false;
     }

   if(!SendNotification(m_lastFormattedMsg))
     {
      m_suppressedCount++;
      return false;
     }

   m_sentCount++;
   return true;
  }

#endif // __P5_NOTIFICATION_MANAGER_MQH__
//+------------------------------------------------------------------+
