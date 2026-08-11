//+------------------------------------------------------------------+
//| 15:00→19:00 XAUUSD セッション BUY 専用EA                       |
//| - 15:00 サーバ時間で建玉なしなら BUY エントリー               |
//| - 19:00 サーバ時間で建玉があれば成行クローズ                   |
//| - SL幅は外部入力 InpSlPips（pips）。Python側で計算して手入力。 |
//| - リスクは口座残高の InpRiskPercent % に制御。                |
//+------------------------------------------------------------------+
#property strict
#property copyright "millions"
#property version   "1.00"

#define DEFAULT_ENTRY_HOUR 15
#define DEFAULT_ENTRY_MINUTE 0
#define DEFAULT_EXIT_HOUR 19
#define DEFAULT_EXIT_MINUTE 0
#define DEFAULT_MAGIC 14011601
#include <common_session_ea.mqh>

int OnInit()
{
   if(!ConfirmSessionEAStartup(true))
      return(INIT_FAILED);

   Print(__FUNCTION__, ": session_buy_ea initialized on ", _Symbol);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Print(__FUNCTION__, ": session_buy_ea deinit, reason=", reason);
}

void OnTick()
{
   // BUY 専用EAとして共通ロジックを呼び出す
   HandleSessionEA(true);
}
