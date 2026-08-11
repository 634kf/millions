from __future__ import annotations

"""MT5セッショントレードログCSVを読み込み、分析しやすい形へ整える。"""

import argparse
from pathlib import Path

import pandas as pd

from millions.mt5_files import SESSION_TRADE_LOG_FILE
from millions.settings import RAW_MT5_RATES_DIR, RAW_MT5_TRADES_DIR, XAUUSD_PIP_SIZE


DATETIME_COLUMNS = ("logged_at", "entry_time", "exit_time")
NUMERIC_COLUMNS = (
    "schema_version",
    "magic",
    "entry_price",
    "exit_price",
    "volume",
    "sl_pips",
    "risk_percent",
    "hidden_sl_price",
    "hard_sl_price",
    "hard_sl_multiplier",
    "balance_before",
    "balance_after",
    "profit",
    "profit_percent",
    "position_id",
    "entry_deal_ticket",
    "exit_deal_ticket",
)
SUMMARY_COLUMNS = (
    "trade_id",
    "entry_time",
    "exit_time",
    "symbol",
    "direction",
    "volume",
    "entry_price",
    "exit_price",
    "realized_pips",
    "sl_pips",
    "realized_r",
    "mae_pips",
    "mfe_pips",
    "profit",
    "profit_percent",
    "close_reason",
)


def default_trade_log_path() -> Path:
    """raw配下の標準トレードログCSVパスを返す。"""

    return RAW_MT5_TRADES_DIR / SESSION_TRADE_LOG_FILE


def load_session_trade_log(path: Path | None = None) -> pd.DataFrame:
    """MT5セッショントレードログCSVを読み込み、日時・数値列を正規化する。"""

    csv_path = path or default_trade_log_path()
    trades = pd.read_csv(csv_path)

    for column in DATETIME_COLUMNS:
        if column in trades.columns:
            trades[column] = pd.to_datetime(trades[column], format="%Y.%m.%d %H:%M:%S")

    if "trade_date" in trades.columns:
        trades["trade_date"] = pd.to_datetime(trades["trade_date"], format="%Y-%m-%d").dt.date

    for column in NUMERIC_COLUMNS:
        if column in trades.columns:
            trades[column] = pd.to_numeric(trades[column], errors="coerce")

    if {"trade_date", "symbol", "direction", "magic"}.issubset(trades.columns):
        trades["trade_id"] = trades.apply(
            lambda row: f"{row['trade_date']:%Y%m%d}_{row['symbol']}_{row['direction']}_{int(row['magic'])}",
            axis=1,
        )

    return add_realized_metrics(trades)


def add_realized_metrics(trades: pd.DataFrame, pip_size: float = XAUUSD_PIP_SIZE) -> pd.DataFrame:
    """実現pips、実現R、保有分数などCSV単体で計算できる列を追加する。"""

    enriched = trades.copy()
    if {"direction", "entry_price", "exit_price"}.issubset(enriched.columns):
        is_buy = enriched["direction"].str.upper().eq("BUY")
        price_move = enriched["exit_price"] - enriched["entry_price"]
        enriched["realized_price_move"] = price_move.where(is_buy, -price_move)
        enriched["realized_pips"] = enriched["realized_price_move"] / pip_size

    if {"realized_pips", "sl_pips"}.issubset(enriched.columns):
        enriched["realized_r"] = enriched["realized_pips"] / enriched["sl_pips"]

    if {"entry_time", "exit_time"}.issubset(enriched.columns):
        enriched["hold_minutes"] = (enriched["exit_time"] - enriched["entry_time"]).dt.total_seconds() / 60

    return enriched


def find_latest_rates_csv(rates_dir: Path = RAW_MT5_RATES_DIR) -> Path:
    """raw配下から最新のM1 rates CSVを探す。"""

    candidates = sorted(rates_dir.glob("*.csv"), key=lambda path: path.stat().st_mtime)
    if not candidates:
        raise FileNotFoundError(f"No rates CSV found: {rates_dir}")

    return candidates[-1]


def load_rates(path: Path) -> pd.DataFrame:
    """MT5 rates CSVを読み込み、time列をdatetimeへ正規化する。"""

    rates = pd.read_csv(path)
    if "time" not in rates.columns:
        raise ValueError(f"Rates CSV has no time column: {path}")

    rates["time"] = pd.to_datetime(rates["time"])
    return rates


def calculate_trade_mae_mfe(trade: pd.Series, rates: pd.DataFrame, pip_size: float = XAUUSD_PIP_SIZE) -> dict[str, float]:
    """1トレードの保有期間中のM1高値安値からMAE/MFEを近似計算する。"""

    window = rates.loc[rates["time"].between(trade["entry_time"], trade["exit_time"])].copy()
    if window.empty:
        return {
            "window_high": float("nan"),
            "window_low": float("nan"),
            "mae_pips": float("nan"),
            "mfe_pips": float("nan"),
            "rates_bars": 0.0,
        }

    window_high = float(window["high"].max())
    window_low = float(window["low"].min())
    entry_price = float(trade["entry_price"])
    direction = str(trade["direction"]).upper()

    if direction == "BUY":
        mae_pips = (entry_price - window_low) / pip_size
        mfe_pips = (window_high - entry_price) / pip_size
    elif direction == "SELL":
        mae_pips = (window_high - entry_price) / pip_size
        mfe_pips = (entry_price - window_low) / pip_size
    else:
        mae_pips = float("nan")
        mfe_pips = float("nan")

    return {
        "window_high": window_high,
        "window_low": window_low,
        "mae_pips": mae_pips,
        "mfe_pips": mfe_pips,
        "rates_bars": float(len(window)),
    }


def enrich_with_rates_metrics(trades: pd.DataFrame, rates: pd.DataFrame) -> pd.DataFrame:
    """トレードログにM1 rates由来のMAE/MFE近似値を追加する。"""

    enriched = trades.copy()
    metrics = [calculate_trade_mae_mfe(row, rates) for _, row in enriched.iterrows()]
    if not metrics:
        return enriched

    return pd.concat([enriched.reset_index(drop=True), pd.DataFrame(metrics)], axis=1)


def summarize_trades(trades: pd.DataFrame) -> pd.DataFrame:
    """人間が確認しやすい主要列だけに絞る。"""

    columns = [column for column in SUMMARY_COLUMNS if column in trades.columns]
    return trades.loc[:, columns]


def latest_session_trade(path: Path | None = None) -> pd.Series:
    """最新のセッショントレード1件を返す。"""

    trades = load_session_trade_log(path)
    if trades.empty:
        raise ValueError("Session trade log is empty")

    if "entry_time" in trades.columns:
        trades = trades.sort_values("entry_time")

    return trades.iloc[-1]


def build_parser() -> argparse.ArgumentParser:
    """コマンドライン実行用の引数パーサーを作る。"""

    parser = argparse.ArgumentParser(description="Read and summarize MT5 session trade logs.")
    parser.add_argument("--path", type=Path, default=default_trade_log_path())
    parser.add_argument("--latest", action="store_true", help="Print only the latest trade")
    parser.add_argument("--summary", action="store_true", help="Print a compact calculated summary")
    parser.add_argument("--rates-path", type=Path, help="Optional M1 rates CSV for MAE/MFE calculation")
    parser.add_argument(
        "--with-latest-rates",
        action="store_true",
        help="Use the newest CSV in data/raw/mt5/rates for MAE/MFE calculation",
    )
    return parser


def main() -> None:
    """CLIの入口。トレードログを読み込み、概要を表示する。"""

    args = build_parser().parse_args()
    if args.rates_path and args.with_latest_rates:
        raise ValueError("Use either --rates-path or --with-latest-rates, not both")

    trades = load_session_trade_log(args.path)

    rates_path = find_latest_rates_csv() if args.with_latest_rates else args.rates_path
    if rates_path:
        trades = enrich_with_rates_metrics(trades, load_rates(rates_path))

    if args.latest:
        if "entry_time" in trades.columns:
            trades = trades.sort_values("entry_time")
        latest_trade = trades.iloc[-1]
        if args.summary:
            print(summarize_trades(latest_trade.to_frame().T).iloc[0].to_string())
        else:
            print(latest_trade.to_string())
        return

    if args.summary:
        print(summarize_trades(trades).to_string(index=False))
    else:
        print(trades.to_string(index=False))


if __name__ == "__main__":
    main()