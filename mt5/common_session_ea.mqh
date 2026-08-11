// 共通セッションEAロジック（15:00エントリー / Long=19:00 Short=18:00クローズ）
// - Python側バックテストと整合するよう、ENTRY/EXITはサーバ時間の指定時刻バーの bid_open を前提とする
// - SL幅（pips）は外部入力 InpSlPips を想定（Pythonで直近max_drawdown_pipsから計算）
// - リスクは口座残高に対するパーセント指定（InpRiskPercent）

#include <Trade/Trade.mqh>
#include <session_trade_log.mqh>

#ifndef DEFAULT_ENTRY_HOUR
#define DEFAULT_ENTRY_HOUR 15
#endif

#ifndef DEFAULT_ENTRY_MINUTE
#define DEFAULT_ENTRY_MINUTE 0
#endif

#ifndef DEFAULT_EXIT_HOUR
#define DEFAULT_EXIT_HOUR 19
#endif

#ifndef DEFAULT_EXIT_MINUTE
#define DEFAULT_EXIT_MINUTE 0
#endif

#ifndef DEFAULT_MAGIC
#define DEFAULT_MAGIC 140116
#endif

input double InpSlPips      = 120.0;   // 損切り幅（pips）- Python側で算出して手入力
input double InpRiskPercent = 1.0;     // 1トレードあたり口座残高のリスク（%）
input ulong  InpMagic       = DEFAULT_MAGIC; // マジックナンバー
input bool   InpSendMail    = true;   // クローズ時にメール送信するか
input string InpMailSubject = "XAU session result";

input double InpPipSize     = 0.10;    // 1pips あたりの価格幅（XAUUSDなら0.10など）

const int SESSION_ENTRY_HOUR = DEFAULT_ENTRY_HOUR;
const int SESSION_ENTRY_MINUTE = DEFAULT_ENTRY_MINUTE;
const int SESSION_EXIT_HOUR = DEFAULT_EXIT_HOUR;
const int SESSION_EXIT_MINUTE = DEFAULT_EXIT_MINUTE;

CTrade trade;

//--- 内部状態
static datetime last_entry_action = 0;  // 直近エントリー実行時刻
static datetime last_exit_action  = 0;  // 直近クローズ実行時刻
static int      last_entry_day_id = -1; // 直近エントリー成功日

//--- ハードSL / 隠れSL 用内部パラメータ（非パラメータ運用）
const double HARD_SL_MIN = 1.10;   // ハードSL係数の下限（隠れSLの1.10倍）
const double HARD_SL_MAX = 1.25;   // ハードSL係数の上限（隠れSLの1.25倍）
const int    CLOSE_RETRY_INTERVAL_SECONDS = 2; // 決済失敗時の再試行間隔

static double g_hard_sl_multiplier = 0.0; // 実際に使用するハードSL係数（初回に乱数で決定）
static double g_hidden_sl_price    = 0.0; // 隠れSLの価格レベル
static bool   g_hidden_sl_active   = false; // 隠れSLが有効かどうか
static double g_entry_balance      = 0.0; // エントリー直前の口座残高（その日のP/L計測用）
static datetime g_entry_time       = 0; // 実建玉時刻
static double g_entry_price        = 0.0; // 実建値
static double g_entry_volume       = 0.0; // 実ロット
static double g_exit_price         = 0.0; // 実決済価格
static double g_hard_sl_price      = 0.0; // ブローカーに置いたハードSL価格
static ulong  g_position_id        = 0; // MT5ポジションID
static ulong  g_entry_deal_ticket  = 0; // エントリー約定チケット
static ulong  g_exit_deal_ticket   = 0; // 決済約定チケット
static bool   g_managed_position_active = false; // このEAが管理する建玉を検知済みか
static string g_pending_close_reason = ""; // 決済完了時に記録する理由

// MT5サーバ時刻を優先して取得する
datetime GetServerNow()
{
   datetime server_now = TimeTradeServer();
   if(server_now > 0)
      return server_now;

   return TimeCurrent();
}

// 日次ガード用の YYYYMMDD 整数を作る
int BuildTradeDayId(const datetime value)
{
   MqlDateTime mt;
   TimeToStruct(value, mt);
   return mt.year * 10000 + mt.mon * 100 + mt.day;
}

// 指定時刻がEXIT時刻に到達済みかを判定する
bool IsExitTimeReached(const MqlDateTime &mt)
{
   if(mt.hour > SESSION_EXIT_HOUR)
      return true;
   if(mt.hour == SESSION_EXIT_HOUR && mt.min >= SESSION_EXIT_MINUTE)
      return true;

   return false;
}

// EXIT時刻以降、またはポジションが日付をまたいだ場合は強制決済対象にする
bool IsScheduledExitDue(const datetime now,
                        const MqlDateTime &mt,
                        ENUM_POSITION_TYPE type,
                        ulong magic)
{
   if(IsExitTimeReached(mt))
      return true;

   datetime position_opened_at = GetOpenPositionTime(type, magic);
   if(position_opened_at <= 0)
      return false;

   return BuildTradeDayId(now) > BuildTradeDayId(position_opened_at);
}

// トレード状態を初期化する
void ResetTradeState()
{
   ResetHiddenSL();
   g_entry_balance = 0.0;
   g_entry_time = 0;
   g_entry_price = 0.0;
   g_entry_volume = 0.0;
   g_exit_price = 0.0;
   g_hard_sl_price = 0.0;
   g_position_id = 0;
   g_entry_deal_ticket = 0;
   g_exit_deal_ticket = 0;
   g_managed_position_active = false;
   g_pending_close_reason = "";
}

// 決済理由を次の完了処理へ引き渡す
void MarkCloseReason(const string close_reason)
{
   g_pending_close_reason = close_reason;
}

// 発注コメントを現在パラメータから組み立てる
string BuildOrderComment(const bool is_buy)
{
   return StringFormat("XAU %s %02d%02d-%02d%02d",
                  is_buy ? "BUY" : "SELL",
                  SESSION_ENTRY_HOUR,
                  SESSION_ENTRY_MINUTE,
                  SESSION_EXIT_HOUR,
                  SESSION_EXIT_MINUTE);
}

// シンボルのロット制約に合わせてロットを丸める
double NormalizeLots(double lots)
{
   double min_lot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double max_lot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lot_step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(lot_step <= 0.0)
      lot_step = 0.01;

   if(lots < min_lot)
      lots = min_lot;
   if(lots > max_lot)
      lots = max_lot;

   lots = MathFloor(lots / lot_step) * lot_step;
   return NormalizeDouble(lots, 2);
}

// 1ロットあたりのpips価値（口座通貨建て）を計算
// - InpPipSize とシンボルの TICK_VALUE / TICK_SIZE から算出
double PipValuePerLot()
{
   double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);//15.9398
   double tick_size  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);//0.001
   if(tick_value <= 0.0 || tick_size <= 0.0)
      return 0.0;

   double factor = InpPipSize / tick_size;//100
   return tick_value * factor;//1593.98
}

// ハードSL係数を一度だけ乱数で決定して返す
double GetHardSlMultiplier()
{
   if(g_hard_sl_multiplier > 0.0)
      return g_hard_sl_multiplier;

   // 初回のみシード設定（ローカル時間ベースで十分）
   MathSrand((int)TimeLocal());

   // 0.0〜1.0 の一様乱数に変換
   double r = (double)MathRand() / 32767.0;
   if(r < 0.0) r = 0.0;
   if(r > 1.0) r = 1.0;

   g_hard_sl_multiplier = HARD_SL_MIN + (HARD_SL_MAX - HARD_SL_MIN) * r;
   Print(__FUNCTION__, ": hard SL multiplier initialized = ", DoubleToString(g_hard_sl_multiplier, 4));
   return g_hard_sl_multiplier;
}

// 隠れSLの状態をリセット
void ResetHiddenSL()
{
   g_hidden_sl_active = false;
   g_hidden_sl_price  = 0.0;
}

// エントリー時に隠れSL価格をセット
void SetHiddenSLOnEntry(const double entry_price, const bool is_buy)
{
   double pip_size = InpPipSize;
   double price_sl = InpSlPips * pip_size;

   if(price_sl <= 0.0)
   {
      ResetHiddenSL();
      return;
   }

   if(is_buy)
      g_hidden_sl_price = entry_price - price_sl;
   else
      g_hidden_sl_price = entry_price + price_sl;

   g_hidden_sl_active = true;
   Print(__FUNCTION__, ": hidden SL set at ", DoubleToString(g_hidden_sl_price, _Digits), " is_buy=", is_buy);
}

// 隠れSL到達を監視し、到達したら成行クローズを試みる
void CheckHiddenSL(const bool is_buy)
{
   if(!g_hidden_sl_active)
      return;

   ENUM_POSITION_TYPE pos_type = is_buy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

   // 既にポジションが無ければ隠れSLは無効化
   if(!HasOpenPosition(pos_type, InpMagic))
   {
      if(!g_managed_position_active)
         ResetHiddenSL();
      return;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool   hit = false;

   if(is_buy)
   {
      if(bid <= g_hidden_sl_price)
         hit = true;
   }
   else
   {
      if(ask >= g_hidden_sl_price)
         hit = true;
   }

   if(!hit)
      return;

   Print(__FUNCTION__, ": hidden SL triggered, price=", is_buy ? bid : ask,
         " hidden_sl=", g_hidden_sl_price, " is_buy=", is_buy);

   MarkCloseReason("hidden_sl");

   bool ok = ClosePositions(pos_type, InpMagic);
   if(!ok)
      Print(__FUNCTION__, ": ClosePositions failed on hidden SL, error=", GetLastError());

   // 隠れSL価格はCSV記録まで保持し、完了処理側でリセットする。
}

// 口座残高の InpRiskPercent% を、SL幅 InpSlPips （pips）でリスク1Rになるようロット計算
double ComputeRiskBasedLots()
{
   if(InpSlPips <= 0.0 || InpRiskPercent <= 0.0)
      return 0.0;

   // MQL5 標準の口座残高取得
   double risk_money = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double pip_value  = PipValuePerLot();
   if(pip_value <= 0.0)
      return 0.0;

   double loss_per_lot = InpSlPips * pip_value;
   if(loss_per_lot <= 0.0)
      return 0.0;

   double lots = risk_money / loss_per_lot;
   return NormalizeLots(lots);
}

// EA起動前に、稼働条件と最大想定損失を確認する
bool ConfirmSessionEAStartup(const bool is_buy)
{
   double lots = ComputeRiskBasedLots();
   double pip_value = PipValuePerLot();
   double planned_loss = lots * InpSlPips * pip_value;
   double hard_mult = GetHardSlMultiplier();
   double hard_sl_pips = InpSlPips * hard_mult;
   double hard_loss = lots * hard_sl_pips * pip_value;

   string direction = is_buy ? "BUY" : "SELL";
   string message = StringFormat(
      "Confirm session EA startup\n\nSymbol: %s\nDirection: %s\nEntry: %02d:%02d server time\nExit: %02d:%02d server time\nMagic: %I64u\n\nSL: %.2f pips\nRisk: %.2f %%\nEstimated lots: %.2f\nPlanned loss: %.2f %s\nHard SL: %.2f pips x %.5f\nHard SL loss: %.2f %s\n\nOK = start EA\nCancel = stop EA",
      _Symbol,
      direction,
      SESSION_ENTRY_HOUR,
      SESSION_ENTRY_MINUTE,
      SESSION_EXIT_HOUR,
      SESSION_EXIT_MINUTE,
      InpMagic,
      InpSlPips,
      InpRiskPercent,
      lots,
      planned_loss,
      AccountInfoString(ACCOUNT_CURRENCY),
      hard_sl_pips,
      hard_mult,
      hard_loss,
      AccountInfoString(ACCOUNT_CURRENCY));

   Print(__FUNCTION__, ": ", message);

   if((bool)MQLInfoInteger(MQL_TESTER))
      return true;

   if(lots <= 0.0 || pip_value <= 0.0)
   {
      MessageBox(message, "Session EA startup blocked", MB_OK | MB_ICONERROR);
      return false;
   }

   int answer = MessageBox(message, "Confirm session EA startup", MB_OKCANCEL | MB_ICONWARNING);
   return answer == IDOK;
}

// 同一シンボルのポジションが方向・マジックを問わず存在するか
bool HasAnyOpenPositionForSymbol(const string symbol)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if((string)PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      return true;
   }
   return false;
}

// 指定タイプ・マジックのポジションがあるか
bool HasOpenPosition(ENUM_POSITION_TYPE type, ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      return true;
   }
   return false;
}

// 指定タイプ・マジックのポジション建値を返す
double GetOpenPositionPrice(ENUM_POSITION_TYPE type, ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      return PositionGetDouble(POSITION_PRICE_OPEN);
   }

   return 0.0;
}

// 指定タイプ・マジックのポジション建玉時刻を返す
datetime GetOpenPositionTime(ENUM_POSITION_TYPE type, ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      return (datetime)PositionGetInteger(POSITION_TIME);
   }

   return 0;
}

// 指定タイプ・マジックのポジションIDを返す
ulong GetOpenPositionIdentifier(ENUM_POSITION_TYPE type, ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      return (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   }

   return 0;
}

// 指定タイプ・マジックのポジション数量を返す
double GetOpenPositionVolume(ENUM_POSITION_TYPE type, ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      return PositionGetDouble(POSITION_VOLUME);
   }

   return 0.0;
}

// 指定タイプ・マジックのポジションを全てクローズ
bool ClosePositions(ENUM_POSITION_TYPE type, ulong magic)
{
   bool all_ok = true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != (long)magic)
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type)
         continue;
      if((string)PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      double volume = PositionGetDouble(POSITION_VOLUME);
      if(volume <= 0.0)
         continue;

      bool res = false;
      res = trade.PositionClose(ticket);

      if(!res)
      {
         Print(__FUNCTION__, ": PositionClose failed, ticket=", ticket, " error=", GetLastError());
         all_ok = false;
      }
      else
      {
         g_exit_deal_ticket = trade.ResultDeal();
         g_exit_price = trade.ResultPrice();
      }
   }
   return all_ok;
}

// 建玉が消えたことを確認してから、通知・記録用の共通完了処理を行う
bool CompleteClosedTradeIfNoPosition(const bool is_buy,
                                     ENUM_POSITION_TYPE pos_type,
                                     const string fallback_close_reason,
                                     const datetime closed_at,
                                     const double balance_before)
{
   if(HasOpenPosition(pos_type, InpMagic))
      return false;

   string close_reason = g_pending_close_reason;
   if(close_reason == "")
      close_reason = fallback_close_reason;

   double balance_after = AccountInfoDouble(ACCOUNT_BALANCE);
   double exit_price = g_exit_price;
   if(exit_price <= 0.0)
      exit_price = is_buy ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                          : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string direction = is_buy ? "BUY" : "SELL";

   Print(__FUNCTION__, ": trade closed, reason=", close_reason,
         " balance before=", balance_before,
         " after=", balance_after);

   bool log_ok = WriteSessionTradeLog(closed_at,
                                      _Symbol,
                                      direction,
                                      InpMagic,
                                      BuildOrderComment(is_buy),
                                      g_entry_time,
                                      closed_at,
                                      g_entry_price,
                                      exit_price,
                                      g_entry_volume,
                                      InpSlPips,
                                      InpRiskPercent,
                                      g_hidden_sl_price,
                                      g_hard_sl_price,
                                      g_hard_sl_multiplier,
                                      close_reason,
                                      balance_before,
                                      balance_after,
                                      g_position_id,
                                      g_entry_deal_ticket,
                                      g_exit_deal_ticket,
                                      "ea_runtime");
   if(!log_ok)
      Print(__FUNCTION__, ": WriteSessionTradeLog failed, error=", GetLastError());

   SendCloseMail(direction,
                 close_reason,
                 closed_at,
                 balance_before,
                 balance_after);

   ResetTradeState();
   last_exit_action = closed_at;
   return true;
}

// クローズ結果をメール送信（簡易版）
void SendCloseMail(const string direction,
                   const string close_reason,
                   const datetime closed_at,
                   const double balance_before,
                   const double balance_after)
{
   if(!InpSendMail)
      return;

   double pnl_amount = balance_after - balance_before;
   double pnl_percent = 0.0;
   if(balance_before > 0.0)
      pnl_percent = (pnl_amount / balance_before) * 100.0;

   string result_label = "FLAT";
   if(pnl_amount > 0.0)
      result_label = "WIN";
   else if(pnl_amount < 0.0)
      result_label = "LOSS";

   string session_label = StringFormat("%02d:%02d-%02d:%02d",
                                       SESSION_ENTRY_HOUR,
                                       SESSION_ENTRY_MINUTE,
                                       SESSION_EXIT_HOUR,
                                       SESSION_EXIT_MINUTE);

   string subject = StringFormat("%s | %s | %s | %s | %s",
                                 InpMailSubject,
                                 session_label,
                                 result_label,
                                 direction,
                                 close_reason);

   string body = StringFormat(
      "Symbol=%s\nComment=%s\nMagic=%I64u\nDirection=%s\nClose reason=%s\nClosed at=%s\nBalance before=%.2f\nBalance after=%.2f\nPnL=%.2f\nPnL %%=%.4f\n",
      _Symbol,
      BuildOrderComment(direction == "BUY"),
      InpMagic,
      direction,
      close_reason,
      TimeToString(closed_at, TIME_DATE | TIME_MINUTES | TIME_SECONDS),
      balance_before,
      balance_after,
      pnl_amount,
      pnl_percent);

   bool ok = SendMail(subject, body);
   if(!ok)
      Print(__FUNCTION__, ": SendMail failed, error=", GetLastError());
}
// Fill_Polcy選択のヘルパー関数
ENUM_ORDER_TYPE_FILLING fillPolicy(){
    long fillType = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fillType & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC){
        return(ORDER_FILLING_IOC);
    }else
   if((fillType & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK){
        return (ORDER_FILLING_FOK);
    }else return(ORDER_FILLING_RETURN);
}

// セッションEA共通処理
// - is_buy = true なら BUY 専用EA挙動、false なら SELL 専用EA挙動
void HandleSessionEA(const bool is_buy)
{
   datetime now = GetServerNow();
   MqlDateTime mt;
   TimeToStruct(now, mt);

   const int cur_hour   = mt.hour;
   const int cur_minute = mt.min;
   const int trade_day_id = BuildTradeDayId(now);

   ENUM_POSITION_TYPE pos_type = is_buy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

   // まずは隠れSLの到達チェック（到達していればここでクローズを試みる）
   CheckHiddenSL(is_buy);

   bool have_pos = HasOpenPosition(pos_type, InpMagic);
   bool have_any_symbol_pos = HasAnyOpenPositionForSymbol(_Symbol);

   if(have_pos)
      g_managed_position_active = true;
   else if(g_managed_position_active)
   {
      double balance_before = (g_entry_balance > 0.0)
                  ? g_entry_balance
                  : AccountInfoDouble(ACCOUNT_BALANCE);
      CompleteClosedTradeIfNoPosition(is_buy,
                                      pos_type,
                                      "external_or_hard_sl",
                                      now,
                                      balance_before);
      return;
   }

   // --- ENTRY: 建玉なし & 15:00 に達した最初のタイミングでエントリー
   if(!have_any_symbol_pos && last_entry_day_id != trade_day_id && cur_hour == SESSION_ENTRY_HOUR && cur_minute == SESSION_ENTRY_MINUTE)
   {
      if((now - last_entry_action) > 60) // 同一分で多重発注しないための簡易ガード
      {
         double lots = ComputeRiskBasedLots();
         if(lots <= 0.0)
         {
            Print(__FUNCTION__, ": invalid lots computed, skip entry");
         }
         else
         {
            double price = is_buy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double sl    = 0.0;  // ハードSLをブローカー側に置く
            double tp    = 0.0; // 利食いは置かず、EXIT時刻までフルホールド

            // エントリー直前の口座残高（その日のP/L測定用）
            double entry_balance_before = AccountInfoDouble(ACCOUNT_BALANCE);

            // 価格ベースSL計算（pips → 価格差）
            double pip_size  = InpPipSize; // 1pipsあたりの価格幅
            double hard_mult        = GetHardSlMultiplier();
            double price_sl_hard    = InpSlPips * hard_mult * pip_size;    // ハードSL用

            // ハードSL価格を計算
            if(is_buy)
               sl              = price - price_sl_hard;
            else
               sl              = price + price_sl_hard;

            sl = NormalizeDouble(sl, _Digits);

            trade.SetExpertMagicNumber((int)InpMagic);
            trade.SetTypeFilling(fillPolicy());

            string order_comment = BuildOrderComment(is_buy);

            bool result = false;
            if(is_buy)
               result = trade.Buy(lots, _Symbol, price, sl, tp, order_comment);
            else
               result = trade.Sell(lots, _Symbol, price, sl, tp, order_comment);

            if(!result)
            {
               Print(__FUNCTION__, ": entry order failed, error=", GetLastError());
            }
            else
            {
               Print(__FUNCTION__, ": entry sent, lots=", lots, " is_buy=", is_buy);
               // 今日のトレード用にエントリー直前残高を保持
               g_entry_balance   = entry_balance_before;
               g_managed_position_active = true;
               g_entry_deal_ticket = trade.ResultDeal();
               g_hard_sl_price = sl;
               // エントリーが通ったので、実約定価格ベースで隠れSLをセットする
               double entry_price_open = GetOpenPositionPrice(pos_type, InpMagic);
               if(entry_price_open <= 0.0)
                  entry_price_open = price;

               datetime entry_time_open = GetOpenPositionTime(pos_type, InpMagic);
               if(entry_time_open <= 0)
                  entry_time_open = now;

               double entry_volume_open = GetOpenPositionVolume(pos_type, InpMagic);
               if(entry_volume_open <= 0.0)
                  entry_volume_open = lots;

               g_entry_time = entry_time_open;
               g_entry_price = entry_price_open;
               g_entry_volume = entry_volume_open;
               g_position_id = GetOpenPositionIdentifier(pos_type, InpMagic);

               SetHiddenSLOnEntry(entry_price_open, is_buy);
               last_entry_action = now;
               last_entry_day_id = trade_day_id;
            }
         }
      }
   }

   // --- EXIT: 建玉あり & EXIT時刻以降なら、ポジションが消えるまで一定間隔で成行クローズを再試行
   if(have_pos && IsScheduledExitDue(now, mt, pos_type, InpMagic))
   {
      // その日のトレード用に、エントリー直前残高を優先して before として扱う
      double balance_before = (g_entry_balance > 0.0)
                  ? g_entry_balance
                  : AccountInfoDouble(ACCOUNT_BALANCE);

      if(last_exit_action > 0 && (now - last_exit_action) < CLOSE_RETRY_INTERVAL_SECONDS)
         return;

      last_exit_action = now;

      MarkCloseReason("scheduled_exit");

      bool ok_try = ClosePositions(pos_type, InpMagic);
      if(!ok_try)
         Print(__FUNCTION__, ": close retry failed, error=", GetLastError());

      bool closed_all = CompleteClosedTradeIfNoPosition(is_buy,
                                                        pos_type,
                                                        "scheduled_exit",
                                                        now,
                                                        balance_before);

      if(!closed_all)
      {
         Print(__FUNCTION__, ": WARNING - positions remain after close retry; will retry, last_error=", GetLastError());
         return;
      }
   }
}

// - メール機能の追加
// - ハードSLと隠れSLの2段階SL構想
//   - ハードSLはパラーメータSLの1.2倍程度に
//   - 隠れSLはパラーメータSLを使用
// - ~~決済時間のランダム化~~
// - EXIT時刻で口座残高が`equity_before`+n%越え
//   - トレーリングtp発動
// - EXIT時刻で口座残高が`equity_before`+n%未満
//   - 即時決済
