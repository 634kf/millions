//+------------------------------------------------------------------+
//|                                                     export_rates.mq5 |
//|                    Export MT5 rates for Python trade support       |
//+------------------------------------------------------------------+
#property script_show_inputs

input string          InpSymbol               = "XAUUSD";
input ENUM_TIMEFRAMES InpTimeframe            = PERIOD_M1;
input int             InpLookbackBusinessDays = 90;
input int             InpCalendarBufferDays   = 14;
input bool            InpExcludeToday         = true;
input bool            InpUseJST               = false;
input int             InpJstOffsetHour        = 9;

bool IsBusinessDay(datetime value)
{
	MqlDateTime date_time;
	TimeToStruct(value, date_time);
	return date_time.day_of_week >= 1 && date_time.day_of_week <= 5;
}

datetime DayStart(datetime value)
{
	return StringToTime(TimeToString(value, TIME_DATE));
}

datetime CurrentServerTime()
{
	datetime current = TimeTradeServer();

	if(current <= 0)
		current = TimeCurrent();

	return current;
}

string TimeframeToText(ENUM_TIMEFRAMES timeframe)
{
	switch(timeframe)
	{
		case PERIOD_M1:  return "M1";
		case PERIOD_M2:  return "M2";
		case PERIOD_M3:  return "M3";
		case PERIOD_M4:  return "M4";
		case PERIOD_M5:  return "M5";
		case PERIOD_M6:  return "M6";
		case PERIOD_M10: return "M10";
		case PERIOD_M12: return "M12";
		case PERIOD_M15: return "M15";
		case PERIOD_M20: return "M20";
		case PERIOD_M30: return "M30";
		case PERIOD_H1:  return "H1";
		case PERIOD_H2:  return "H2";
		case PERIOD_H3:  return "H3";
		case PERIOD_H4:  return "H4";
		case PERIOD_H6:  return "H6";
		case PERIOD_H8:  return "H8";
		case PERIOD_H12: return "H12";
		case PERIOD_D1:  return "D1";
		case PERIOD_W1:  return "W1";
		case PERIOD_MN1: return "MN1";
		default:         return "UNKNOWN";
	}
}

datetime ConvertOutputTime(datetime server_time)
{
	if(!InpUseJST)
		return server_time;

	return server_time + InpJstOffsetHour * 3600;
}

int CountBusinessDaysInRates(MqlRates &rates[], int count)
{
	int days = 0;
	datetime previous_day = 0;

	for(int i = 0; i < count; i++)
	{
		datetime day = DayStart(rates[i].time);

		if(day == previous_day)
			continue;

		previous_day = day;

		if(IsBusinessDay(day))
			days++;
	}

	return days;
}

bool FindStartIndexForLastBusinessDays(MqlRates &rates[], int count, int required_days, int &start_index)
{
	if(count <= 0 || required_days <= 0)
		return false;

	datetime previous_day = 0;
	datetime target_day = 0;
	int found_days = 0;

	for(int i = count - 1; i >= 0; i--)
	{
		datetime day = DayStart(rates[i].time);

		if(!IsBusinessDay(day) || day == previous_day)
			continue;

		previous_day = day;
		found_days++;

		if(found_days == required_days)
		{
			target_day = day;
			break;
		}
	}

	if(target_day == 0)
		return false;

	for(int i = 0; i < count; i++)
	{
		if(DayStart(rates[i].time) == target_day)
		{
			start_index = i;
			return true;
		}
	}

	return false;
}

bool BuildBusinessDayRange(
	int lookback_days,
	bool exclude_today,
	datetime &from_time,
	datetime &to_time,
	string &from_date_text,
	string &to_date_text
)
{
	if(lookback_days <= 0)
	{
		Print("InpLookbackBusinessDays must be greater than zero: ", lookback_days);
		return false;
	}

	datetime today_start = DayStart(CurrentServerTime());
	datetime cursor = exclude_today ? today_start - 86400 : today_start;
	datetime oldest_business_day = 0;
	datetime newest_business_day = 0;
	int counted = 0;

	while(counted < lookback_days)
	{
		if(IsBusinessDay(cursor))
		{
			counted++;
			oldest_business_day = cursor;

			if(newest_business_day == 0)
				newest_business_day = cursor;
		}

		cursor -= 86400;

		if(today_start - cursor > 86400 * 4000)
		{
			Print("Failed to build business day range.");
			return false;
		}
	}

	from_time = oldest_business_day;
	to_time = newest_business_day + 86400 - 1;
	from_date_text = TimeToString(oldest_business_day, TIME_DATE);
	to_date_text = TimeToString(newest_business_day, TIME_DATE);
	return true;
}

string BuildFileName(string symbol, ENUM_TIMEFRAMES timeframe, int lookback_days, string from_date_text, string to_date_text)
{
	string filename = symbol + "_" + TimeframeToText(timeframe) + "_" + IntegerToString(lookback_days)
		+ "bd_" + from_date_text + "_to_" + to_date_text;

	StringReplace(filename, ".", "-");
	return filename + ".csv";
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

	datetime from_time = 0;
	datetime to_time = 0;
	datetime copy_from_time = 0;
	string from_date_text = "";
	string to_date_text = "";

	if(!BuildBusinessDayRange(InpLookbackBusinessDays, InpExcludeToday, from_time, to_time, from_date_text, to_date_text))
		return;

	copy_from_time = from_time - InpCalendarBufferDays * 86400;

	long max_bars = TerminalInfoInteger(TERMINAL_MAXBARS);
	Print("Terminal max bars in chart: ", max_bars);
	Print("Target range: ",
		TimeToString(from_time, TIME_DATE | TIME_SECONDS),
		" - ",
		TimeToString(to_time, TIME_DATE | TIME_SECONDS));
	Print("Copy range with calendar buffer: ",
		TimeToString(copy_from_time, TIME_DATE | TIME_SECONDS),
		" - ",
		TimeToString(to_time, TIME_DATE | TIME_SECONDS),
		", buffer_days=", InpCalendarBufferDays);

	MqlRates rates[];
	ResetLastError();
	int copied = CopyRates(symbol, InpTimeframe, copy_from_time, to_time, rates);
	int error = GetLastError();

	Print("CopyRates copied=", copied,
		", error=", error,
		", symbol=", symbol,
		", timeframe=", TimeframeToText(InpTimeframe),
		", from=", TimeToString(copy_from_time, TIME_DATE | TIME_SECONDS),
		", to=", TimeToString(to_time, TIME_DATE | TIME_SECONDS));

	if(copied <= 0)
	{
		Print("CopyRates failed: ", error);
		return;
	}

	ArraySetAsSeries(rates, false);

	int fetched_business_days = CountBusinessDaysInRates(rates, copied);
	Print("Fetched range: ",
		TimeToString(rates[0].time, TIME_DATE | TIME_SECONDS),
		" - ",
		TimeToString(rates[copied - 1].time, TIME_DATE | TIME_SECONDS));
	Print("Fetched business days: ", fetched_business_days, " / requested: ", InpLookbackBusinessDays);

	if(max_bars > 0 && copied >= max_bars)
	{
		Print("Copied bars reached TERMINAL_MAXBARS. Increase MT5 Options > Charts > Max bars in chart if older history is needed.",
			" copied=", copied,
			", terminal_max_bars=", max_bars);
	}

	int export_start_index = 0;

	if(!FindStartIndexForLastBusinessDays(rates, copied, InpLookbackBusinessDays, export_start_index))
	{
		Print("Not enough trading days in fetched rates. Increase InpCalendarBufferDays or MT5 max bars/history.",
			" fetched=", fetched_business_days,
			", requested=", InpLookbackBusinessDays);
		return;
	}

	from_date_text = TimeToString(DayStart(rates[export_start_index].time), TIME_DATE);
	to_date_text = TimeToString(DayStart(rates[copied - 1].time), TIME_DATE);
	int export_rows = copied - export_start_index;

	Print("Export range: ",
		TimeToString(rates[export_start_index].time, TIME_DATE | TIME_SECONDS),
		" - ",
		TimeToString(rates[copied - 1].time, TIME_DATE | TIME_SECONDS));
	Print("Export rows: ", export_rows);

	string filename = BuildFileName(symbol, InpTimeframe, InpLookbackBusinessDays, from_date_text, to_date_text);
	int handle = FileOpen(filename, FILE_WRITE | FILE_CSV | FILE_ANSI, ',');

	if(handle == INVALID_HANDLE)
	{
		Print("FileOpen failed: ", GetLastError(), ", filename=", filename);
		return;
	}

	FileWrite(handle,
		"time",
		"time_msc",
		"symbol",
		"timeframe",
		"open",
		"high",
		"low",
		"close",
		"tick_volume",
		"spread",
		"real_volume");

	for(int i = export_start_index; i < copied; i++)
	{
		datetime output_time = ConvertOutputTime(rates[i].time);
		ulong time_msc = (ulong)rates[i].time * 1000;

		FileWrite(handle,
			TimeToString(output_time, TIME_DATE | TIME_SECONDS),
			IntegerToString(time_msc),
			symbol,
			TimeframeToText(InpTimeframe),
			DoubleToString(rates[i].open, _Digits),
			DoubleToString(rates[i].high, _Digits),
			DoubleToString(rates[i].low, _Digits),
			DoubleToString(rates[i].close, _Digits),
			IntegerToString(rates[i].tick_volume),
			IntegerToString(rates[i].spread),
			IntegerToString(rates[i].real_volume));
	}

	FileClose(handle);

	Print("Export completed: ", filename);
	Print("Rows: ", export_rows);
	Print("Path: ", TerminalInfoString(TERMINAL_DATA_PATH) + "\\MQL5\\Files\\" + filename);
}
