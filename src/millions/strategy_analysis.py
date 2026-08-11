from __future__ import annotations

"""方向別の時間決済戦略を検証するための共通処理。"""

from datetime import date, datetime
from datetime import time
from pathlib import Path
from typing import Any, NamedTuple

import pandas as pd

from millions.settings import (
	ENTRY_TIME,
	LONG_EXIT_TIME,
	OPERATION_RECORDS_DIR,
	SHORT_EXIT_TIME,
	TICK_SIZE,
	XAUUSD_PIP_SIZE,
)


DEFAULT_PERIOD_SPECS: tuple[tuple[str, int, int], ...] = (
	("90-61", 61, 90),
	("60-31", 31, 60),
	("30-1", 1, 30),
	("10-1", 1, 10),
)
OPERATION_PERIOD_SPECS: tuple[tuple[str, int, int], ...] = (
	("90-1", 1, 90),
	*DEFAULT_PERIOD_SPECS,
)
LC_CANDIDATE_QUANTILES: tuple[float, ...] = (0.70, 0.75, 0.80)


class DirectionalLabels(NamedTuple):
	analysis: pd.DataFrame
	all_days: pd.DataFrame
	low_return_excluded_days: pd.DataFrame


class DirectionalMaeMfe(NamedTuple):
	trades: pd.DataFrame
	long_trade_window: pd.DataFrame
	short_trade_window: pd.DataFrame


def hhmm(value: time) -> str:
	return value.strftime("%H:%M")


def build_directional_trade_labels(
	rates: pd.DataFrame,
	entry_time: time = ENTRY_TIME,
	long_exit_time: time = LONG_EXIT_TIME,
	short_exit_time: time = SHORT_EXIT_TIME,
	low_return_drop_count: int = 0,
) -> DirectionalLabels:
	entry_hhmm = hhmm(entry_time)
	long_exit_hhmm = hhmm(long_exit_time)
	short_exit_hhmm = hhmm(short_exit_time)

	entry_rows = (
		rates.loc[
			rates["server_time"].eq(entry_hhmm),
			["server_date", "time", "open", "high", "low", "close", "spread"],
		]
		.rename(
			columns={
				"time": "entry_at",
				"open": "entry_price",
				"high": "entry_high",
				"low": "entry_low",
				"close": "entry_close",
				"spread": "entry_spread",
			}
		)
	)
	long_exit_rows = (
		rates.loc[
			rates["server_time"].eq(long_exit_hhmm),
			["server_date", "time", "open", "high", "low", "close", "spread"],
		]
		.rename(
			columns={
				"time": "long_exit_at",
				"open": "long_exit_price",
				"high": "long_exit_high",
				"low": "long_exit_low",
				"close": "long_exit_close",
				"spread": "long_exit_spread",
			}
		)
	)
	short_exit_rows = (
		rates.loc[
			rates["server_time"].eq(short_exit_hhmm),
			["server_date", "time", "open", "high", "low", "close", "spread"],
		]
		.rename(
			columns={
				"time": "short_exit_at",
				"open": "short_exit_price",
				"high": "short_exit_high",
				"low": "short_exit_low",
				"close": "short_exit_close",
				"spread": "short_exit_spread",
			}
		)
	)

	trade_labels = (
		entry_rows.merge(long_exit_rows, on="server_date", how="inner")
		.merge(short_exit_rows, on="server_date", how="inner")
	)
	trade_labels["long_hold_minutes"] = (
		trade_labels["long_exit_at"] - trade_labels["entry_at"]
	).dt.total_seconds() / 60
	trade_labels["short_hold_minutes"] = (
		trade_labels["short_exit_at"] - trade_labels["entry_at"]
	).dt.total_seconds() / 60
	trade_labels["long_return"] = trade_labels["long_exit_price"] - trade_labels["entry_price"]
	trade_labels["short_return"] = trade_labels["entry_price"] - trade_labels["short_exit_price"]
	trade_labels["long_was_profitable"] = trade_labels["long_return"].gt(0)
	trade_labels["short_was_profitable"] = trade_labels["short_return"].gt(0)
	trade_labels["best_side"] = trade_labels[["long_return", "short_return"]].idxmax(axis=1).str.replace("_return", "") # type: ignore
	trade_labels["best_direction_return"] = trade_labels[["long_return", "short_return"]].max(axis=1)

	low_return_excluded_days = (
		trade_labels.nsmallest(low_return_drop_count, "best_direction_return").copy()
		if low_return_drop_count > 0
		else trade_labels.iloc[0:0].copy()
	)
	analysis = (
		trade_labels.drop(index=low_return_excluded_days.index)
		.sort_values("server_date")
		.reset_index(drop=True)
	)

	return DirectionalLabels(
		analysis=analysis,
		all_days=trade_labels.copy(),
		low_return_excluded_days=low_return_excluded_days,
	)


def build_directional_mae_mfe(
	rates: pd.DataFrame,
	trade_labels: pd.DataFrame,
	entry_time: time = ENTRY_TIME,
	long_exit_time: time = LONG_EXIT_TIME,
	short_exit_time: time = SHORT_EXIT_TIME,
) -> DirectionalMaeMfe:
	entry_hhmm = hhmm(entry_time)
	long_exit_hhmm = hhmm(long_exit_time)
	short_exit_hhmm = hhmm(short_exit_time)

	long_trade_window = rates.loc[
		rates["server_time"].between(entry_hhmm, long_exit_hhmm),
		["server_date", "time", "high", "low"],
	].copy()
	short_trade_window = rates.loc[
		rates["server_time"].between(entry_hhmm, short_exit_hhmm),
		["server_date", "time", "high", "low"],
	].copy()

	long_window_extremes = (
		long_trade_window.groupby("server_date", sort=True)
		.agg(
			long_window_high=("high", "max"),
			long_window_low=("low", "min"),
			long_window_bars=("time", "size"),
		)
		.reset_index()
	)
	short_window_extremes = (
		short_trade_window.groupby("server_date", sort=True)
		.agg(
			short_window_high=("high", "max"),
			short_window_low=("low", "min"),
			short_window_bars=("time", "size"),
		)
		.reset_index()
	)

	trades = (
		trade_labels.merge(long_window_extremes, on="server_date", how="inner")
		.merge(short_window_extremes, on="server_date", how="inner")
	)
	trades["long_upside_from_entry"] = trades["long_window_high"] - trades["entry_price"]
	trades["long_downside_from_entry"] = trades["entry_price"] - trades["long_window_low"]
	trades["short_upside_from_entry"] = trades["short_window_high"] - trades["entry_price"]
	trades["short_downside_from_entry"] = trades["entry_price"] - trades["short_window_low"]
	trades["long_mfe"] = trades["long_upside_from_entry"]
	trades["long_mae"] = trades["long_downside_from_entry"]
	trades["short_mfe"] = trades["short_downside_from_entry"]
	trades["short_mae"] = trades["short_upside_from_entry"]

	return DirectionalMaeMfe(
		trades=trades,
		long_trade_window=long_trade_window,
		short_trade_window=short_trade_window,
	)


def build_profitable_direction_summary(trades: pd.DataFrame) -> pd.DataFrame:
	profitable_long_trades = trades.loc[trades["long_was_profitable"]].copy()
	profitable_short_trades = trades.loc[trades["short_was_profitable"]].copy()

	return pd.concat(
		{
			"profitable_long": profitable_long_trades[["long_mfe", "long_mae", "long_return"]].quantile(
				[0.25, 0.50, 0.70, 0.75, 0.90]
			).T,
			"profitable_short": profitable_short_trades[["short_mfe", "short_mae", "short_return"]].quantile(
				[0.25, 0.50, 0.70, 0.75, 0.90]
			).T,
		},
		names=["side", "metric"],
	)


def build_side_low_opportunity_summary(
	trades: pd.DataFrame,
	thresholds: list[float] | tuple[float, ...] = (5, 10, 15, 20),
) -> pd.DataFrame:
	rows = []
	for threshold in thresholds:
		long_profitable = trades["long_return"].gt(0)
		short_profitable = trades["short_return"].gt(0)
		long_low_opportunity = long_profitable & trades["long_return"].lt(threshold)
		short_low_opportunity = short_profitable & trades["short_return"].lt(threshold)
		rows.extend(
			[
				{
					"side": "long",
					"threshold": threshold,
					"profitable_days": int(long_profitable.sum()),
					"low_opportunity_days": int(long_low_opportunity.sum()),
					"usable_profitable_days": int((long_profitable & ~long_low_opportunity).sum()),
					"total_days": len(trades),
					"low_opportunity_rate_all_days": float(long_low_opportunity.mean()),
					"low_opportunity_rate_profitable_days": float(long_low_opportunity.sum() / long_profitable.sum())
					if long_profitable.any()
					else 0.0,
				},
				{
					"side": "short",
					"threshold": threshold,
					"profitable_days": int(short_profitable.sum()),
					"low_opportunity_days": int(short_low_opportunity.sum()),
					"usable_profitable_days": int((short_profitable & ~short_low_opportunity).sum()),
					"total_days": len(trades),
					"low_opportunity_rate_all_days": float(short_low_opportunity.mean()),
					"low_opportunity_rate_profitable_days": float(short_low_opportunity.sum() / short_profitable.sum())
					if short_profitable.any()
					else 0.0,
				},
			]
		)

	return pd.DataFrame(rows)


def build_period_trend_summary(
	trades: pd.DataFrame,
	daily: pd.DataFrame,
	period_specs: tuple[tuple[str, int, int], ...] = DEFAULT_PERIOD_SPECS,
) -> pd.DataFrame:
	recent_trade_context = _build_recent_trade_context(trades, daily)
	rows = []
	for period, start_days_ago, end_days_ago in period_specs:
		period_data = _select_period_data(recent_trade_context, start_days_ago, end_days_ago)
		profitable_long_returns = period_data.loc[
			period_data["long_was_profitable"], "long_return"
		]
		profitable_short_returns = period_data.loc[
			period_data["short_was_profitable"], "short_return"
		]
		rows.append(
			{
				"period": period,
				"days": len(period_data),
				"start_date": period_data["server_date"].min(),
				"end_date": period_data["server_date"].max(),
				"daily_range_median": period_data["range"].median(),
				"daily_range_p75": period_data["range"].quantile(0.75),
				"long_return_median": profitable_long_returns.median(),
				"short_return_median": profitable_short_returns.median(),
				"long_return_p75": profitable_long_returns.quantile(0.75),
				"short_return_p75": profitable_short_returns.quantile(0.75),
				"long_profitable_rate": period_data["long_was_profitable"].mean(),
				"short_profitable_rate": period_data["short_was_profitable"].mean(),
			}
		)

	return pd.DataFrame(rows)


def build_period_lc_summary(
	trades: pd.DataFrame,
	daily: pd.DataFrame,
	period_specs: tuple[tuple[str, int, int], ...] = DEFAULT_PERIOD_SPECS,
) -> pd.DataFrame:
	recent_trade_context = _build_recent_trade_context(trades, daily)
	rows = []
	for period, start_days_ago, end_days_ago in period_specs:
		period_data = _select_period_data(recent_trade_context, start_days_ago, end_days_ago)
		profitable_long = period_data.loc[period_data["long_was_profitable"]]
		profitable_short = period_data.loc[period_data["short_was_profitable"]]

		long_mae_p75 = profitable_long["long_mae"].quantile(0.75)
		short_mae_p75 = profitable_short["short_mae"].quantile(0.75)
		long_return_median = profitable_long["long_return"].median()
		short_return_median = profitable_short["short_return"].median()
		long_return_p75 = profitable_long["long_return"].quantile(0.75)
		short_return_p75 = profitable_short["short_return"].quantile(0.75)

		rows.append(
			{
				"period": period,
				"days": len(period_data),
				"profitable_long_days": len(profitable_long),
				"profitable_short_days": len(profitable_short),
				"long_mae_p75": long_mae_p75,
				"short_mae_p75": short_mae_p75,
				"long_return_median_to_lc": long_return_median / long_mae_p75,
				"short_return_median_to_lc": short_return_median / short_mae_p75,
				"long_return_p75_to_lc": long_return_p75 / long_mae_p75,
				"short_return_p75_to_lc": short_return_p75 / short_mae_p75,
			}
		)

	return pd.DataFrame(rows)


def build_mae_window_comparison_summary(trades: pd.DataFrame) -> pd.DataFrame:
	comparison = trades.copy()
	comparison["long_mae_15_18"] = comparison["entry_price"] - comparison["short_window_low"]
	comparison["long_mae_15_19"] = comparison["entry_price"] - comparison["long_window_low"]
	comparison["short_mae_15_18"] = comparison["short_window_high"] - comparison["entry_price"]
	comparison["short_mae_15_19"] = comparison["long_window_high"] - comparison["entry_price"]
	comparison["long_extra_hour_mae_add"] = comparison["long_mae_15_19"] - comparison["long_mae_15_18"]
	comparison["short_extra_hour_mae_add"] = comparison["short_mae_15_19"] - comparison["short_mae_15_18"]

	sample_masks = {
		"all_days": pd.Series(True, index=comparison.index),
		"profitable_long_days": comparison["long_was_profitable"],
		"profitable_short_days": comparison["short_was_profitable"],
		"both_profitable_days": comparison["long_was_profitable"] & comparison["short_was_profitable"],
	}
	rows = []
	for sample, mask in sample_masks.items():
		data = comparison.loc[mask]
		rows.append(
			{
				"sample": sample,
				"days": len(data),
				"long_mae_15_18_p75": data["long_mae_15_18"].quantile(0.75),
				"long_mae_15_19_p75": data["long_mae_15_19"].quantile(0.75),
				"long_extra_add_p75": data["long_extra_hour_mae_add"].quantile(0.75),
				"long_extra_increased_days": int(data["long_extra_hour_mae_add"].gt(0).sum()),
				"short_mae_15_18_p75": data["short_mae_15_18"].quantile(0.75),
				"short_mae_15_19_p75": data["short_mae_15_19"].quantile(0.75),
				"short_extra_add_p75": data["short_extra_hour_mae_add"].quantile(0.75),
				"short_extra_increased_days": int(data["short_extra_hour_mae_add"].gt(0).sum()),
			}
		)

	return pd.DataFrame(rows)


def build_side_lc_candidate_summary(
	trades: pd.DataFrame,
	daily: pd.DataFrame,
	side: str,
	period_specs: tuple[tuple[str, int, int], ...] = OPERATION_PERIOD_SPECS,
	quantiles: tuple[float, ...] = LC_CANDIDATE_QUANTILES,
) -> pd.DataFrame:
	if side not in {"long", "short"}:
		raise ValueError(f"Unknown side: {side}")

	recent_trade_context = _build_recent_trade_context(trades, daily)
	profitable_column = f"{side}_was_profitable"
	mae_column = f"{side}_mae"
	return_column = f"{side}_return"
	rows = []

	for period, start_days_ago, end_days_ago in period_specs:
		period_data = _select_period_data(recent_trade_context, start_days_ago, end_days_ago)
		profitable = period_data.loc[period_data[profitable_column]]
		row: dict[str, object] = {
			"period": period,
			"days": len(period_data),
			"profitable_days": len(profitable),
		}

		for quantile in quantiles:
			label = f"p{int(quantile * 100)}"
			sl_distance = profitable[mae_column].quantile(quantile)
			sl_pips = sl_distance / XAUUSD_PIP_SIZE
			return_median = profitable[return_column].median()
			return_p75 = profitable[return_column].quantile(0.75)
			row[f"{label}_sl_pips"] = sl_pips
			row[f"{label}_survival_rate"] = profitable[mae_column].lt(sl_distance).mean()
			row[f"{label}_median_to_lc"] = return_median / sl_distance
			row[f"{label}_p75_to_lc"] = return_p75 / sl_distance

		rows.append(row)

	return pd.DataFrame(rows)


def build_operation_record(
	*,
	rates_path: Path,
	trades: pd.DataFrame,
	period_trend_summary: pd.DataFrame,
	period_lc_summary: pd.DataFrame,
	sl_summary: pd.DataFrame,
	daily: pd.DataFrame,
	record_date: date | None = None,
) -> dict[str, object]:
	latest_server_date = trades["server_date"].max()
	record_date = record_date or date.today()
	direction_outcome_summary, _ = build_direction_outcome_summary(trades)
	long_lc_candidate_summary = build_side_lc_candidate_summary(trades, daily, "long")
	short_lc_candidate_summary = build_side_lc_candidate_summary(trades, daily, "short")

	return {
		"record_date": record_date.isoformat(),
		"data_as_of": _isoformat_value(latest_server_date),
		"rates_file": rates_path.name,
		"analysis_days": int(len(trades)),
		"entry_time": hhmm(ENTRY_TIME),
		"long_exit_time": hhmm(LONG_EXIT_TIME),
		"short_exit_time": hhmm(SHORT_EXIT_TIME),
		"direction_outcome_summary": _dataframe_records(direction_outcome_summary),
		"period_trend_summary": _dataframe_records(period_trend_summary),
		"long_lc_candidate_summary": _dataframe_records(long_lc_candidate_summary),
		"short_lc_candidate_summary": _dataframe_records(short_lc_candidate_summary),
		"decision_side": "",
		"decision_reason": "",
		"market_condition": "",
		"lc_candidate": "",
		"entry_plan": "",
		"result": "",
		"reflection": "",
		"tags": "",
	}


def write_operation_record_markdown(
	record: dict[str, object],
	output_dir: Path = OPERATION_RECORDS_DIR,
) -> Path:
	output_dir.mkdir(parents=True, exist_ok=True)
	record_date = str(record["record_date"])
	markdown_path = output_dir / f"{record_date}_operation_record.md"

	markdown_path.write_text(_format_operation_record_markdown(record), encoding="utf-8")
	return markdown_path


def build_direction_outcome_summary(trades: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
	long_profitable = trades["long_return"].gt(0)
	short_profitable = trades["short_return"].gt(0)
	both_profitable = long_profitable & short_profitable
	both_unprofitable = ~long_profitable & ~short_profitable
	long_only_profitable = long_profitable & ~short_profitable
	short_only_profitable = ~long_profitable & short_profitable

	summary = pd.DataFrame(
		[
			{"outcome": "long_only_profitable", "days": int(long_only_profitable.sum())},
			{"outcome": "short_only_profitable", "days": int(short_only_profitable.sum())},
			{"outcome": "both_profitable", "days": int(both_profitable.sum())},
			{"outcome": "both_unprofitable", "days": int(both_unprofitable.sum())},
			{"outcome": "total_days", "days": len(trades)},
			{"outcome": "profitable_long_days", "days": int(long_profitable.sum())},
			{"outcome": "profitable_short_days", "days": int(short_profitable.sum())},
		]
	)

	by_day = trades[
		[
			"server_date",
			"long_return",
			"short_return",
		]
	].copy()
	by_day["long_was_profitable"] = long_profitable
	by_day["short_was_profitable"] = short_profitable
	by_day["outcome"] = "both_unprofitable"
	by_day.loc[long_only_profitable, "outcome"] = "long_only_profitable"
	by_day.loc[short_only_profitable, "outcome"] = "short_only_profitable"
	by_day.loc[both_profitable, "outcome"] = "both_profitable"

	return summary, by_day


def build_sl_candidate_summary(
	trades: pd.DataFrame,
	long_trade_window: pd.DataFrame,
	short_trade_window: pd.DataFrame,
) -> tuple[pd.DataFrame, pd.DataFrame]:
	profitable_long_trades = trades.loc[trades["long_was_profitable"]].copy()
	profitable_short_trades = trades.loc[trades["short_was_profitable"]].copy()
	sl_candidate_specs = [
		("profitable_long_mae_p70", "long", profitable_long_trades["long_mae"].quantile(0.70)),
		("profitable_long_mae_p75", "long", profitable_long_trades["long_mae"].quantile(0.75)),
		("profitable_long_mae_p80", "long", profitable_long_trades["long_mae"].quantile(0.80)),
		("profitable_short_mae_p70", "short", profitable_short_trades["short_mae"].quantile(0.70)),
		("profitable_short_mae_p75", "short", profitable_short_trades["short_mae"].quantile(0.75)),
		("profitable_short_mae_p80", "short", profitable_short_trades["short_mae"].quantile(0.80)),
	]

	trade_windows_by_side_and_date = {
		("long", server_date): window.sort_values("time")
		for server_date, window in long_trade_window.groupby("server_date", sort=True)
	}
	trade_windows_by_side_and_date.update(
		{
			("short", server_date): window.sort_values("time")
			for server_date, window in short_trade_window.groupby("server_date", sort=True)
		}
	)

	def simulate_sl_candidate(side: str, sl_distance: float) -> pd.DataFrame:
		sl_pips = sl_distance / XAUUSD_PIP_SIZE
		rows = []
		for trade in trades.itertuples(index=False):
			window = trade_windows_by_side_and_date[(side, trade.server_date)]
			entry_price = float(trade.entry_price) # type: ignore

			if side == "long":
				sl_price = entry_price - sl_distance
				hit_rows = window.loc[window["low"].le(sl_price)]
				raw_return = float(trade.long_return) # type: ignore
				was_profitable = bool(trade.long_was_profitable)
			elif side == "short":
				sl_price = entry_price + sl_distance
				hit_rows = window.loc[window["high"].ge(sl_price)]
				raw_return = float(trade.short_return) # type: ignore
				was_profitable = bool(trade.short_was_profitable)
			else:
				raise ValueError(f"Unknown side: {side}")

			sl_hit = not hit_rows.empty
			rows.append(
				{
					"server_date": trade.server_date,
					"side": side,
					"sl_pips": sl_pips,
					"sl_price": sl_price,
					"sl_hit": sl_hit,
					"sl_hit_at": pd.NaT if not sl_hit else hit_rows.iloc[0]["time"],
					"was_profitable_without_sl": was_profitable,
					"raw_return": raw_return,
					"return_with_sl": -sl_distance if sl_hit else raw_return,
				}
			)

		return pd.DataFrame(rows)

	sl_simulations = pd.concat(
		[
			simulate_sl_candidate(side=side, sl_distance=float(sl_distance)).assign(candidate=name)
			for name, side, sl_distance in sl_candidate_specs
		],
		ignore_index=True,
	)
	sl_candidate_summary = (
		sl_simulations.groupby(["candidate", "side", "sl_pips"], sort=False)
		.agg(
			trades=("server_date", "size"),
			sl_hit_rate=("sl_hit", "mean"),
			profitable_days_sl_hit_rate=(
				"sl_hit",
				lambda values: values[sl_simulations.loc[values.index, "was_profitable_without_sl"]].mean(),
			),
			raw_profitable_rate=("was_profitable_without_sl", "mean"),
			realized_profitable_rate=("return_with_sl", lambda values: values.gt(0).mean()),
			raw_return_mean=("raw_return", "mean"),
			return_with_sl_mean=("return_with_sl", "mean"),
			return_with_sl_median=("return_with_sl", "median"),
			worst_return_with_sl=("return_with_sl", "min"),
			best_return_with_sl=("return_with_sl", "max"),
		)
		.reset_index()
	)
	sl_candidate_summary["profitable_days_sl_survival_rate"] = (
		1 - sl_candidate_summary["profitable_days_sl_hit_rate"]
	)

	return sl_candidate_summary, sl_simulations


def _build_recent_trade_context(trades: pd.DataFrame, daily: pd.DataFrame) -> pd.DataFrame:
	recent_trade_context = trades.merge(
		daily[["server_date", "range"]],
		on="server_date",
		how="left",
	).sort_values("server_date").reset_index(drop=True)
	recent_trade_context["days_ago"] = len(recent_trade_context) - recent_trade_context.index
	return recent_trade_context


def _select_period_data(
	recent_trade_context: pd.DataFrame,
	start_days_ago: int,
	end_days_ago: int,
) -> pd.DataFrame:
	return recent_trade_context.loc[
		recent_trade_context["days_ago"].between(start_days_ago, end_days_ago)
	]


def _format_operation_record_markdown(record: dict[str, object]) -> str:
	return f"""# Operation Record {record['record_date']}

## Auto Snapshot

- data_as_of: {record['data_as_of']}
- rates_file: {record['rates_file']}
- entry_time: {record['entry_time']}
- long_exit_time: {record['long_exit_time']}
- short_exit_time: {record['short_exit_time']}

### Summary: Direction Outcome

{_format_markdown_table(record['direction_outcome_summary'])}

### Summary: Period Trend

{_format_markdown_table(record['period_trend_summary'])}

### Long: LC Candidates

{_format_markdown_table(record['long_lc_candidate_summary'])}

### Short: LC Candidates

{_format_markdown_table(record['short_lc_candidate_summary'])}

## Decision

- decision_side: {record['decision_side']}
- decision_reason: {record['decision_reason']}
- market_condition: {record['market_condition']}
- lc_candidate: {record['lc_candidate']}
- entry_plan: {record['entry_plan']}

## Result

- result: {record['result']}

## Reflection

- reflection: {record['reflection']}
- tags: {record['tags']}
"""


def _float_or_none(value: object) -> float | None:
	if _is_missing(value):
		return None
	return _round_to_tick(float(value)) # type: ignore


def _isoformat_value(value: object) -> str:
	if isinstance(value, (date, datetime)):
		return value.isoformat()
	return str(value)


def _dataframe_records(frame: pd.DataFrame) -> list[dict[str, object]]:
	return [
		{str(key): _record_value(value) for key, value in row.items()}
		for row in frame.to_dict(orient="records")
	]


def _record_value(value: object) -> object:
	if _is_missing(value):
		return ""
	if isinstance(value, (date, datetime)):
		return value.isoformat()
	if isinstance(value, int):
		return value
	if isinstance(value, float):
		return _round_to_tick(value)
	return value


def _format_markdown_table(rows: object) -> str:
	if not isinstance(rows, list) or len(rows) == 0:
		return ""
	columns = list(rows[0].keys())
	header = "| " + " | ".join(columns) + " |"
	separator = "| " + " | ".join(["---"] * len(columns)) + " |"
	body = [
		"| " + " | ".join(_format_markdown_value(row.get(column, "")) for column in columns) + " |"
		for row in rows
	]
	return "\n".join([header, separator, *body])


def _format_markdown_value(value: object) -> str:
	if value is None:
		return ""
	return str(value)


def _is_missing(value: Any) -> bool:
	return bool(pd.isna(value))


def _round_to_tick(value: float, tick_size: float = TICK_SIZE) -> float:
	decimals = max(0, len(str(tick_size).split(".")[-1]))
	return round(round(value / tick_size) * tick_size, decimals)