// セッショントレード結果CSVログ

#ifndef SESSION_TRADE_LOG_MQH
#define SESSION_TRADE_LOG_MQH

const string SESSION_TRADE_LOG_FILE = "session_trade_log.csv";
const int    SESSION_TRADE_LOG_SCHEMA_VERSION = 2;

bool IsSessionTradeLogTesting()
{
	return (bool)MQLInfoInteger(MQL_TESTER);
}

string SessionTradeLogHeaderLine()
{
	return "schema_version,logged_at,trade_date,symbol,direction,magic,order_comment,entry_time,exit_time,entry_price,exit_price,volume,sl_pips,risk_percent,hidden_sl_price,hard_sl_price,hard_sl_multiplier,close_reason,balance_before,balance_after,profit,profit_percent,position_id,entry_deal_ticket,exit_deal_ticket,source";
}

string FormatLogDouble(const double value, const int digits)
{
	return DoubleToString(value, digits);
}

string FormatLogDateTime(const datetime value)
{
	if(value <= 0)
		return "";

	return TimeToString(value, TIME_DATE | TIME_MINUTES | TIME_SECONDS);
}

string FormatLogTradeDate(const datetime value)
{
	if(value <= 0)
		return "";

	MqlDateTime mt;
	TimeToStruct(value, mt);
	return StringFormat("%04d-%02d-%02d", mt.year, mt.mon, mt.day);
}

bool WriteSessionTradeLogHeaderIfNeeded(const int handle)
{
	if(FileSize(handle) > 0)
		return true;

	FileWrite(handle,
				 "schema_version",
				 "logged_at",
				 "trade_date",
				 "symbol",
				 "direction",
				 "magic",
				 "order_comment",
				 "entry_time",
				 "exit_time",
				 "entry_price",
				 "exit_price",
				 "volume",
				 "sl_pips",
				 "risk_percent",
				 "hidden_sl_price",
				 "hard_sl_price",
				 "hard_sl_multiplier",
				 "close_reason",
				 "balance_before",
				 "balance_after",
				 "profit",
				 "profit_percent",
				 "position_id",
				 "entry_deal_ticket",
				 "exit_deal_ticket",
				 "source");

	return true;
}

string BuildSessionTradeLogLine(const datetime logged_at,
										  const string symbol,
										  const string direction,
										  const ulong magic,
										  const string order_comment,
										  const datetime entry_time,
										  const datetime exit_time,
										  const double entry_price,
										  const double exit_price,
										  const double volume,
										  const double sl_pips,
										  const double risk_percent,
										  const double hidden_sl_price,
										  const double hard_sl_price,
										  const double hard_sl_multiplier,
										  const string close_reason,
										  const double balance_before,
										  const double balance_after,
										  const double profit,
										  const double profit_percent,
										  const ulong position_id,
										  const ulong entry_deal_ticket,
										  const ulong exit_deal_ticket,
										  const string source)
{
	return StringFormat("%d,%s,%s,%s,%s,%I64u,%s,%s,%s,%.5f,%.5f,%.2f,%.2f,%.2f,%.5f,%.5f,%.5f,%s,%.2f,%.2f,%.2f,%.4f,%I64u,%I64u,%I64u,%s",
							  SESSION_TRADE_LOG_SCHEMA_VERSION,
							  FormatLogDateTime(logged_at),
							  FormatLogTradeDate(entry_time),
							  symbol,
							  direction,
							  magic,
							  order_comment,
							  FormatLogDateTime(entry_time),
							  FormatLogDateTime(exit_time),
							  entry_price,
							  exit_price,
							  volume,
							  sl_pips,
							  risk_percent,
							  hidden_sl_price,
							  hard_sl_price,
							  hard_sl_multiplier,
							  close_reason,
							  balance_before,
							  balance_after,
							  profit,
							  profit_percent,
							  position_id,
							  entry_deal_ticket,
							  exit_deal_ticket,
							  source);
}

void PrintSessionTradeLogForTester(const datetime logged_at,
										 const string symbol,
										 const string direction,
										 const ulong magic,
										 const string order_comment,
										 const datetime entry_time,
										 const datetime exit_time,
										 const double entry_price,
										 const double exit_price,
										 const double volume,
										 const double sl_pips,
										 const double risk_percent,
										 const double hidden_sl_price,
										 const double hard_sl_price,
										 const double hard_sl_multiplier,
										 const string close_reason,
										 const double balance_before,
										 const double balance_after,
										 const double profit,
										 const double profit_percent,
										 const ulong position_id,
										 const ulong entry_deal_ticket,
										 const ulong exit_deal_ticket,
										 const string source)
{
	Print("========== SESSION TRADE LOG ==========");
	Print("schema_version: ", SESSION_TRADE_LOG_SCHEMA_VERSION, " | source: ", source, " | logged_at: ", FormatLogDateTime(logged_at));
	Print("trade: ", FormatLogTradeDate(entry_time), " ", symbol, " ", direction, " | magic: ", magic, " | comment: ", order_comment);
	Print("time: entry=", FormatLogDateTime(entry_time), " | exit=", FormatLogDateTime(exit_time), " | close_reason=", close_reason);
	Print("price: entry=", FormatLogDouble(entry_price, 3), " | exit=", FormatLogDouble(exit_price, 3), " | volume=", FormatLogDouble(volume, 2));
	Print("risk: sl_pips=", FormatLogDouble(sl_pips, 2), " | risk_percent=", FormatLogDouble(risk_percent, 2), " | hidden_sl=", FormatLogDouble(hidden_sl_price, 3), " | hard_sl=", FormatLogDouble(hard_sl_price, 3), " | hard_mult=", FormatLogDouble(hard_sl_multiplier, 5));
	Print("balance: before=", FormatLogDouble(balance_before, 2), " | after=", FormatLogDouble(balance_after, 2), " | profit=", FormatLogDouble(profit, 2), " | profit_percent=", FormatLogDouble(profit_percent, 4));
	Print("tickets: position_id=", position_id, " | entry_deal=", entry_deal_ticket, " | exit_deal=", exit_deal_ticket);
	Print("csv_row: ",
			BuildSessionTradeLogLine(logged_at,
								 symbol,
								 direction,
								 magic,
								 order_comment,
								 entry_time,
								 exit_time,
								 entry_price,
								 exit_price,
								 volume,
								 sl_pips,
								 risk_percent,
								 hidden_sl_price,
								 hard_sl_price,
								 hard_sl_multiplier,
								 close_reason,
								 balance_before,
								 balance_after,
								 profit,
								 profit_percent,
								 position_id,
								 entry_deal_ticket,
								 exit_deal_ticket,
								 source));
	Print("=======================================");
}

bool WriteSessionTradeLog(const datetime logged_at,
								  const string symbol,
								  const string direction,
								  const ulong magic,
								  const string order_comment,
								  const datetime entry_time,
								  const datetime exit_time,
								  const double entry_price,
								  const double exit_price,
								  const double volume,
								  const double sl_pips,
								  const double risk_percent,
								  const double hidden_sl_price,
								  const double hard_sl_price,
								  const double hard_sl_multiplier,
								  const string close_reason,
								  const double balance_before,
								  const double balance_after,
								  const ulong position_id,
								  const ulong entry_deal_ticket,
								  const ulong exit_deal_ticket,
								  const string source)
{
	double profit = balance_after - balance_before;
	double profit_percent = 0.0;
	if(balance_before > 0.0)
		profit_percent = (profit / balance_before) * 100.0;

	if(IsSessionTradeLogTesting())
	{
		PrintSessionTradeLogForTester(logged_at,
									 symbol,
									 direction,
									 magic,
									 order_comment,
									 entry_time,
									 exit_time,
									 entry_price,
									 exit_price,
									 volume,
									 sl_pips,
									 risk_percent,
									 hidden_sl_price,
									 hard_sl_price,
									 hard_sl_multiplier,
									 close_reason,
									 balance_before,
									 balance_after,
									 profit,
									 profit_percent,
									 position_id,
									 entry_deal_ticket,
									 exit_deal_ticket,
									 source);
		return true;
	}

	int handle = FileOpen(SESSION_TRADE_LOG_FILE,
								 FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ,
								 ',');
	if(handle == INVALID_HANDLE)
	{
		Print(__FUNCTION__, ": FileOpen failed, file=", SESSION_TRADE_LOG_FILE, " error=", GetLastError());
		return false;
	}

	bool ok = WriteSessionTradeLogHeaderIfNeeded(handle);
	if(ok)
	{
		FileSeek(handle, 0, SEEK_END);

		FileWrite(handle,
					 SESSION_TRADE_LOG_SCHEMA_VERSION,
					 FormatLogDateTime(logged_at),
					 FormatLogTradeDate(entry_time),
					 symbol,
					 direction,
					 magic,
					 order_comment,
					 FormatLogDateTime(entry_time),
					 FormatLogDateTime(exit_time),
					 entry_price,
					 exit_price,
					 volume,
					 sl_pips,
					 risk_percent,
					 hidden_sl_price,
					 hard_sl_price,
					 hard_sl_multiplier,
					 close_reason,
					 balance_before,
					 balance_after,
					 profit,
					 profit_percent,
					 position_id,
					 entry_deal_ticket,
					 exit_deal_ticket,
					 source);
	}

	FileClose(handle);
	return ok;
}

#endif
