from pathlib import Path
from datetime import date, time, timedelta, timezone


PROJECT_ROOT = Path(__file__).resolve().parents[2]

SYMBOL = "XAUUSD"
DEFAULT_TIMEFRAME = "M1"
TICK_SIZE: float = 0.001
XAUUSD_PIP_SIZE: float = 0.1

MT5_TERMINAL_ID = "8122CDED2D790B4C6584F3C4DF04854D"
MT5_FILES_DIR = (
	Path("/mnt/c/Users/msmsi/AppData/Roaming/MetaQuotes/Terminal")
	/ MT5_TERMINAL_ID
	/ "MQL5"
	/ "Files"
)

DATA_DIR = PROJECT_ROOT / "data"
RAW_DATA_DIR = DATA_DIR / "raw"
RAW_MT5_DIR = RAW_DATA_DIR / "mt5"
RAW_MT5_RATES_DIR = RAW_MT5_DIR / "rates"
RAW_MT5_TICKS_DIR = RAW_MT5_DIR / "ticks"
RAW_MT5_TRADES_DIR = RAW_MT5_DIR / "trades"
PROCESSED_DATA_DIR = DATA_DIR / "processed"
OPERATION_RECORDS_DIR = PROCESSED_DATA_DIR / "operation_records"

# トレード設定（MT5サーバー時間基準）
ENTRY_TIME: time = time(hour=15, minute=0)
LONG_EXIT_TIME: time = time(hour=19, minute=0)
SHORT_EXIT_TIME: time = time(hour=18, minute=0)
