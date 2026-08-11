//+------------------------------------------------------------------+
//| 15:00→18:00 XAUUSD セッション SELL 専用EA                      |
//| - 15:00 サーバ時間で建玉なしなら SELL エントリー              |
//| - 18:00 サーバ時間で建玉があれば成行クローズ                   |
//| - SL幅は外部入力 InpSlPips（pips）。Python側で計算して手入力。 |
//| - リスクは口座残高の InpRiskPercent % に制御。                |
//+------------------------------------------------------------------+
#property strict
#property copyright "millions"
#property version   "1.00"

#define DEFAULT_ENTRY_HOUR 15
#define DEFAULT_ENTRY_MINUTE 0
#define DEFAULT_EXIT_HOUR 18
#define DEFAULT_EXIT_MINUTE 0
#define DEFAULT_MAGIC 14011602
#include <common_session_ea.mqh>

int OnInit()
{
   if(!ConfirmSessionEAStartup(false))
      return(INIT_FAILED);

   Print(__FUNCTION__, ": session_sell_ea initialized on ", _Symbol);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Print(__FUNCTION__, ": session_sell_ea deinit, reason=", reason);
}

void OnTick()
{
   // SELL 専用EAとして共通ロジックを呼び出す
   HandleSessionEA(false);
}
