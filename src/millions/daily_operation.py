from __future__ import annotations

"""日々の運用判断Markdownを作成するCLI。"""

import argparse
from pathlib import Path

from millions.market_features import (
	aggregate_daily_rates,
	build_quality_report,
	find_latest_raw_rates_csv,
	load_rates_csv,
)
from millions.settings import OPERATION_RECORDS_DIR
from millions import strategy_analysis


def build_operation_report(rates_path: Path | None = None, output_dir: Path = OPERATION_RECORDS_DIR) -> Path:
	path = rates_path or find_latest_raw_rates_csv()
	rates = load_rates_csv(path)
	daily = aggregate_daily_rates(rates)
	labels = strategy_analysis.build_directional_trade_labels(rates)
	mae_mfe = strategy_analysis.build_directional_mae_mfe(rates, labels.analysis)
	sl_summary, _ = strategy_analysis.build_sl_candidate_summary(
		mae_mfe.trades,
		mae_mfe.long_trade_window,
		mae_mfe.short_trade_window,
	)
	period_trend_summary = strategy_analysis.build_period_trend_summary(mae_mfe.trades, daily)
	period_lc_summary = strategy_analysis.build_period_lc_summary(mae_mfe.trades, daily)
	record = strategy_analysis.build_operation_record(
		rates_path=path,
		trades=mae_mfe.trades,
		period_trend_summary=period_trend_summary,
		period_lc_summary=period_lc_summary,
		sl_summary=sl_summary,
		daily=daily,
	)

	return strategy_analysis.write_operation_record_markdown(record, output_dir=output_dir)


def build_parser() -> argparse.ArgumentParser:
	parser = argparse.ArgumentParser(description="Create a daily operation Markdown report.")
	parser.add_argument("--path", type=Path, default=None, help="Rates CSV path. Defaults to latest raw rates CSV.")
	parser.add_argument("--output-dir", type=Path, default=OPERATION_RECORDS_DIR)
	return parser


def main() -> None:
	args = build_parser().parse_args()
	path = args.path or find_latest_raw_rates_csv()
	rates = load_rates_csv(path)
	quality = build_quality_report(rates, path)
	report_path = build_operation_report(path, output_dir=args.output_dir)

	print("rates_path:", path)
	print("report_path:", report_path)
	print()
	print("quality:")
	print(quality.to_series().to_string())


if __name__ == "__main__":
	main()