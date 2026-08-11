from __future__ import annotations

"""M1レートデータを読み込み、トレード支援用の特徴量へ加工する。

このモジュールでは時刻をすべてMT5サーバー時間として扱う。
JSTへの変換は行わない。

使用例:
  PYTHONPATH=src .venv/bin/python -m millions.market_features
"""

import argparse
from dataclasses import dataclass
from pathlib import Path

import pandas as pd

from millions.settings import DEFAULT_TIMEFRAME, RAW_MT5_RATES_DIR, SYMBOL


ENTRY_TIME = "15:00"
TIME_FORMAT = "%Y.%m.%d %H:%M:%S"
RATE_COLUMNS = (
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
    "real_volume",
)


@dataclass(frozen=True)
class RateQualityReport:
    """M1レートCSVが分析に使える状態かを見るための簡易レポート。"""

    path: Path
    rows: int
    first_time: pd.Timestamp
    last_time: pd.Timestamp
    trading_days: int
    duplicate_times: int
    null_values: int
    monotonic_time: bool
    invalid_ohlc_rows: int
    negative_spread_rows: int
    intraday_non_m1_gaps: int
    session_gaps: int

    def to_series(self) -> pd.Series:
        """表示やCSV保存をしやすい1行のSeriesへ変換する。"""

        return pd.Series(
            {
                "path": str(self.path),
                "rows": self.rows,
                "first_time": self.first_time,
                "last_time": self.last_time,
                "trading_days": self.trading_days,
                "duplicate_times": self.duplicate_times,
                "null_values": self.null_values,
                "monotonic_time": self.monotonic_time,
                "invalid_ohlc_rows": self.invalid_ohlc_rows,
                "negative_spread_rows": self.negative_spread_rows,
                "intraday_non_m1_gaps": self.intraday_non_m1_gaps,
                "session_gaps": self.session_gaps,
            }
        )


def find_latest_raw_rates_csv(
    directory: Path = RAW_MT5_RATES_DIR,
    symbol: str = SYMBOL,
    timeframe: str = DEFAULT_TIMEFRAME,
) -> Path:
    """取り込み済みraw ratesから最新CSVを探す。"""

    pattern = f"{symbol}_{timeframe}_*bd_*.csv"
    candidates = [path for path in directory.glob(pattern) if path.is_file()]

    if not candidates:
        raise FileNotFoundError(f"No raw rates CSV found: {directory / pattern}")

    return max(candidates, key=lambda path: path.stat().st_mtime)


def load_rates_csv(path: Path) -> pd.DataFrame:
    """MT5が出力したrates CSVを読み込み、分析しやすい型へ整える。

    ``time`` はMT5サーバー時間のnaive datetimeとして扱う。
    ``server_date`` は同じくMT5サーバー時間の日付で、日次集約のキーに使う。
    """

    rates = pd.read_csv(path, usecols=list(RATE_COLUMNS))
    rates.columns = [column.strip() for column in rates.columns]

    rates["time"] = pd.to_datetime(rates["time"], format=TIME_FORMAT)
    rates["time_msc"] = pd.to_numeric(rates["time_msc"], downcast="integer")

    numeric_columns = [
        "open",
        "high",
        "low",
        "close",
        "tick_volume",
        "spread",
        "real_volume",
    ]
    rates[numeric_columns] = rates[numeric_columns].apply(pd.to_numeric)

    rates = rates.sort_values("time").reset_index(drop=True)
    rates["server_date"] = rates["time"].dt.date
    rates["server_time"] = rates["time"].dt.strftime("%H:%M")
    rates["range"] = rates["high"] - rates["low"]
    rates["body"] = rates["close"] - rates["open"]

    return rates


def build_quality_report(rates: pd.DataFrame, path: Path) -> RateQualityReport:
    """読み込んだM1データの基本品質を確認する。"""

    invalid_ohlc = (
        (rates["high"] < rates[["open", "close"]].max(axis=1))
        | (rates["low"] > rates[["open", "close"]].min(axis=1))
        | (rates["high"] < rates["low"])
    )
    gaps = rates["time"].diff()
    same_day = rates["server_date"].eq(rates["server_date"].shift())
    non_m1_gap = gaps.ne(pd.Timedelta(minutes=1)) & gaps.notna()

    return RateQualityReport(
        path=path,
        rows=len(rates),
        first_time=rates["time"].iloc[0],
        last_time=rates["time"].iloc[-1],
        trading_days=rates["server_date"].nunique(),
        duplicate_times=int(rates["time"].duplicated().sum()),
        null_values=int(rates.isna().sum().sum()),
        monotonic_time=bool(rates["time"].is_monotonic_increasing),
        invalid_ohlc_rows=int(invalid_ohlc.sum()),
        negative_spread_rows=int((rates["spread"] < 0).sum()),
        intraday_non_m1_gaps=int((non_m1_gap & same_day).sum()),
        session_gaps=int((non_m1_gap & ~same_day).sum()),
    )


def aggregate_daily_rates(rates: pd.DataFrame) -> pd.DataFrame:
    """M1データをMT5サーバー日付ごとの日次OHLCへ集約する。"""

    daily = (
        rates.groupby("server_date", sort=True)
        .agg(
            first_time=("time", "first"),
            last_time=("time", "last"),
            open=("open", "first"),
            high=("high", "max"),
            low=("low", "min"),
            close=("close", "last"),
            bars=("time", "size"),
            tick_volume=("tick_volume", "sum"),
            spread_median=("spread", "median"),
            spread_p95=("spread", lambda values: values.quantile(0.95)),
        )
        .reset_index()
    )
    daily["range"] = daily["high"] - daily["low"]
    daily["body"] = daily["close"] - daily["open"]
    daily["is_bullish"] = daily["close"] > daily["open"]
    daily["is_bearish"] = daily["close"] < daily["open"]

    return daily


def build_parser() -> argparse.ArgumentParser:
    """コマンドライン実行用の引数パーサーを作る。"""

    parser = argparse.ArgumentParser(description="Load and inspect MT5 M1 rates CSV.")
    parser.add_argument("--path", type=Path, default=None)
    return parser


def main() -> None:
    """最新のraw ratesを読み込み、品質チェックと日次集約の概要を表示する。"""

    args = build_parser().parse_args()
    path = args.path or find_latest_raw_rates_csv()
    rates = load_rates_csv(path)
    report = build_quality_report(rates, path)
    daily = aggregate_daily_rates(rates)

    print(report.to_series().to_string())
    print("\nDaily tail:")
    print(daily.tail().to_string(index=False))


if __name__ == "__main__":
    main()