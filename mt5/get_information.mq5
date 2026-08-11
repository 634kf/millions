//+------------------------------------------------------------------+
//|                                                get_information.mq5 |
//|                      Broker and symbol information dump for MT5   |
//+------------------------------------------------------------------+
#property script_show_inputs

input string InpSymbol = "XAUUSD";

void PrintStringValue(const string key, const string value)
{
	Print(key, ": ", value);
}

void PrintIntegerValue(const string key, const long value)
{
	Print(key, ": ", value);
}

void PrintDoubleValue(const string key, const double value)
{
	Print(key, ": ", DoubleToString(value, 10));
}

string SecondsToTimeText(const datetime value)
{
	int seconds = (int)value;
	int hours = seconds / 3600;
	int minutes = (seconds % 3600) / 60;
	return StringFormat("%02d:%02d", hours, minutes);
}

string DayOfWeekText(const int day)
{
	switch(day)
	{
		case 0: return "Sunday";
		case 1: return "Monday";
		case 2: return "Tuesday";
		case 3: return "Wednesday";
		case 4: return "Thursday";
		case 5: return "Friday";
		case 6: return "Saturday";
		default: return "Unknown";
	}
}

void PrintTradeSessions(const string symbol)
{
	Print("--- Trade sessions ---");

	for(int day = 0; day < 7; day++)
	{
		bool found = false;

		for(uint session = 0; session < 24; session++)
		{
			datetime from_time;
			datetime to_time;

			if(!SymbolInfoSessionTrade(symbol, (ENUM_DAY_OF_WEEK)day, session, from_time, to_time))
				break;

			found = true;
			Print("session.", DayOfWeekText(day), ".", session, ": ", SecondsToTimeText(from_time), "-", SecondsToTimeText(to_time));
		}

		if(!found)
			Print("session.", DayOfWeekText(day), ": closed");
	}
}

void PrintSymbolInformation(const string symbol)
{
	Print("--- Symbol information ---");
	PrintStringValue("symbol", symbol);
	PrintStringValue("description", SymbolInfoString(symbol, SYMBOL_DESCRIPTION));
	PrintStringValue("path", SymbolInfoString(symbol, SYMBOL_PATH));
	PrintStringValue("currency_base", SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE));
	PrintStringValue("currency_profit", SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT));
	PrintStringValue("currency_margin", SymbolInfoString(symbol, SYMBOL_CURRENCY_MARGIN));

	PrintIntegerValue("digits", SymbolInfoInteger(symbol, SYMBOL_DIGITS));
	PrintDoubleValue("point", SymbolInfoDouble(symbol, SYMBOL_POINT));
	PrintDoubleValue("tick_size", SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE));
	PrintDoubleValue("tick_value", SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE));
	PrintDoubleValue("contract_size", SymbolInfoDouble(symbol, SYMBOL_TRADE_CONTRACT_SIZE));

	PrintDoubleValue("volume_min", SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN));
	PrintDoubleValue("volume_max", SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX));
	PrintDoubleValue("volume_step", SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP));
	PrintDoubleValue("volume_limit", SymbolInfoDouble(symbol, SYMBOL_VOLUME_LIMIT));

	PrintIntegerValue("spread_points", SymbolInfoInteger(symbol, SYMBOL_SPREAD));
	PrintIntegerValue("spread_float", SymbolInfoInteger(symbol, SYMBOL_SPREAD_FLOAT));
	PrintIntegerValue("stops_level_points", SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL));
	PrintIntegerValue("freeze_level_points", SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL));

	PrintIntegerValue("trade_mode", SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE));
	PrintIntegerValue("trade_calc_mode", SymbolInfoInteger(symbol, SYMBOL_TRADE_CALC_MODE));
	PrintIntegerValue("trade_execution_mode", SymbolInfoInteger(symbol, SYMBOL_TRADE_EXEMODE));

	PrintDoubleValue("margin_initial", SymbolInfoDouble(symbol, SYMBOL_MARGIN_INITIAL));
	PrintDoubleValue("margin_maintenance", SymbolInfoDouble(symbol, SYMBOL_MARGIN_MAINTENANCE));
	PrintDoubleValue("margin_hedged", SymbolInfoDouble(symbol, SYMBOL_MARGIN_HEDGED));

	PrintIntegerValue("swap_mode", SymbolInfoInteger(symbol, SYMBOL_SWAP_MODE));
	PrintDoubleValue("swap_long", SymbolInfoDouble(symbol, SYMBOL_SWAP_LONG));
	PrintDoubleValue("swap_short", SymbolInfoDouble(symbol, SYMBOL_SWAP_SHORT));
	PrintIntegerValue("swap_rollover_3days", SymbolInfoInteger(symbol, SYMBOL_SWAP_ROLLOVER3DAYS));
}

void PrintAccountInformation()
{
	Print("--- Account information ---");
	PrintStringValue("company", AccountInfoString(ACCOUNT_COMPANY));
	PrintStringValue("server", AccountInfoString(ACCOUNT_SERVER));
	PrintStringValue("account_currency", AccountInfoString(ACCOUNT_CURRENCY));

	PrintIntegerValue("login", AccountInfoInteger(ACCOUNT_LOGIN));
	PrintIntegerValue("leverage", AccountInfoInteger(ACCOUNT_LEVERAGE));
	PrintIntegerValue("trade_mode", AccountInfoInteger(ACCOUNT_TRADE_MODE));
	PrintIntegerValue("margin_mode", AccountInfoInteger(ACCOUNT_MARGIN_MODE));
	PrintIntegerValue("stopout_mode", AccountInfoInteger(ACCOUNT_MARGIN_SO_MODE));

	PrintDoubleValue("balance", AccountInfoDouble(ACCOUNT_BALANCE));
	PrintDoubleValue("equity", AccountInfoDouble(ACCOUNT_EQUITY));
	PrintDoubleValue("margin", AccountInfoDouble(ACCOUNT_MARGIN));
	PrintDoubleValue("free_margin", AccountInfoDouble(ACCOUNT_MARGIN_FREE));
	PrintDoubleValue("margin_level", AccountInfoDouble(ACCOUNT_MARGIN_LEVEL));
	PrintDoubleValue("stopout_call", AccountInfoDouble(ACCOUNT_MARGIN_SO_CALL));
	PrintDoubleValue("stopout_stopout", AccountInfoDouble(ACCOUNT_MARGIN_SO_SO));
}

void PrintServerTimeInformation()
{
	Print("--- Time information ---");
	PrintStringValue("time_trade_server", TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS));
	PrintStringValue("time_current", TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS));
	PrintStringValue("time_local", TimeToString(TimeLocal(), TIME_DATE | TIME_SECONDS));
}

void OnStart()
{
	string symbol = InpSymbol;

	if(symbol == "")
		symbol = _Symbol;

	if(!SymbolSelect(symbol, true))
	{
		Print("Failed to select symbol: ", symbol, ", error=", GetLastError());
		return;
	}

	Print("========================================");
	Print("MT5 information dump start");
	Print("========================================");

	PrintServerTimeInformation();
	PrintAccountInformation();
	PrintSymbolInformation(symbol);
	PrintTradeSessions(symbol);

	Print("========================================");
	Print("MT5 information dump end");
	Print("========================================");
}
