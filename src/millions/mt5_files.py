from __future__ import annotations

"""MT5が出力したCSVファイルをWSL側のdata/rawへ取り込む。

使用例:
    PYTHONPATH=src .venv/bin/python -m millions.mt5_files
"""

import argparse
import shutil
from pathlib import Path

from millions.settings import (
    DEFAULT_TIMEFRAME,
    MT5_FILES_DIR,
    RAW_MT5_RATES_DIR,
    RAW_MT5_TRADES_DIR,
    SYMBOL,
)


SESSION_TRADE_LOG_FILE = "session_trade_log.csv"


WINDOWS_ARTIFACT_PATTERNS = (
    "*:Zone.Identifier",
    "*.Zone.Identifier",
    "Zone.Identifier",
)


def cleanup_windows_artifacts(directory: Path) -> list[Path]:
    """Windows由来の不要な副産物ファイルを削除する。

    WindowsからWSLへファイルをコピーしたとき、環境によっては
    ``Zone.Identifier`` 系のファイルが付くことがある。分析対象には
    不要なので、見つけたものだけ削除して、削除したパスを返す。
    """

    removed: list[Path] = []

    if not directory.exists():
        return removed

    for pattern in WINDOWS_ARTIFACT_PATTERNS:
        for path in directory.glob(pattern):
            if path.is_file():
                path.unlink()
                removed.append(path)

    return removed


def find_latest_rates_csv(
    source_dir: Path = MT5_FILES_DIR,
    symbol: str = SYMBOL,
    timeframe: str = DEFAULT_TIMEFRAME,
) -> Path:
    """MT5の出力先から最新のレートCSVを探す。

    ``export_rates.mq5`` が出力するファイル名は
    ``XAUUSD_M1_90bd_YYYY-MM-DD_to_YYYY-MM-DD.csv`` のような形式。
    同じ形式のファイルが複数ある場合は、更新時刻が一番新しいものを返す。
    """

    pattern = f"{symbol}_{timeframe}_*bd_*.csv"
    candidates = [path for path in source_dir.glob(pattern) if path.is_file()]

    if not candidates:
        raise FileNotFoundError(f"No MT5 rates CSV found: {source_dir / pattern}")

    return max(candidates, key=lambda path: path.stat().st_mtime)


def import_latest_rates_csv(
    source_dir: Path = MT5_FILES_DIR,
    destination_dir: Path = RAW_MT5_RATES_DIR,
    symbol: str = SYMBOL,
    timeframe: str = DEFAULT_TIMEFRAME,
) -> Path:
    """最新のMT5レートCSVを ``data/raw/mt5/rates`` へコピーする。

    コピー元はWindows側のMT5 ``MQL5/Files`` ディレクトリ。
    コピー先ディレクトリがなければ作成し、コピー後に不要なWindows由来の
    副産物ファイルを削除する。戻り値はコピー後のCSVパス。
    """

    source_path = find_latest_rates_csv(source_dir, symbol, timeframe)
    destination_dir.mkdir(parents=True, exist_ok=True)

    destination_path = destination_dir / source_path.name
    shutil.copy2(source_path, destination_path)
    cleanup_windows_artifacts(destination_dir)

    return destination_path


def find_session_trade_log(source_dir: Path = MT5_FILES_DIR) -> Path:
    """MT5の出力先からセッショントレードログCSVを探す。"""

    source_path = source_dir / SESSION_TRADE_LOG_FILE
    if not source_path.is_file():
        raise FileNotFoundError(f"No MT5 session trade log found: {source_path}")

    return source_path


def import_session_trade_log(
    source_dir: Path = MT5_FILES_DIR,
    destination_dir: Path = RAW_MT5_TRADES_DIR,
) -> Path:
    """MT5のセッショントレードログCSVを ``data/raw/mt5/trades`` へコピーする。"""

    source_path = find_session_trade_log(source_dir)
    destination_dir.mkdir(parents=True, exist_ok=True)

    destination_path = destination_dir / source_path.name
    shutil.copy2(source_path, destination_path)
    cleanup_windows_artifacts(destination_dir)

    return destination_path


def build_parser() -> argparse.ArgumentParser:
    """コマンドライン実行用の引数パーサーを作る。"""

    parser = argparse.ArgumentParser(description="Import MT5 export files into data/raw.")
    parser.add_argument("--kind", choices=("rates", "trades"), default="rates")
    parser.add_argument("--source-dir", type=Path, default=MT5_FILES_DIR)
    parser.add_argument("--destination-dir", type=Path)
    parser.add_argument("--symbol", default=SYMBOL)
    parser.add_argument("--timeframe", default=DEFAULT_TIMEFRAME)
    return parser


def main() -> None:
    """CLIの入口。最新CSVを取り込み、コピー先パスを表示する。"""

    args = build_parser().parse_args()
    if args.kind == "trades":
        imported_path = import_session_trade_log(
            source_dir=args.source_dir,
            destination_dir=args.destination_dir or RAW_MT5_TRADES_DIR,
        )
    else:
        imported_path = import_latest_rates_csv(
            source_dir=args.source_dir,
            destination_dir=args.destination_dir or RAW_MT5_RATES_DIR,
            symbol=args.symbol,
            timeframe=args.timeframe,
        )
    print(imported_path)


if __name__ == "__main__":
    main()