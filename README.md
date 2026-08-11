2026-07-19 11:30:43
# プロジェクトの概要
- 判断・根拠・結果・反省を同じ形式で残し続けるシステムの作成
## トレード支援
## トレード分析
## 判断事例の蓄積
## How To Use
- 1. MT5側で直近90日の分足生成スクリプトを実行
- 2. windows側からプロジェクトにデータを持ってくる
  - `PYTHONPATH=src .venv/bin/python -m millions.mt5_files`
- 3. レポート作成
  - `PYTHONPATH=src .venv/bin/python -m millions.daily_operation`
  - 品質確認も同時に表示する
  - 出力先: "data/processed/operation_records/YYYY-MM-DD_operation_record.md"
- 4. トレード結果のローカル移動・Python読み込み
  - サーバPCの"MQL5\Files\session_trade_log.csv"をローカルの"data/raw/mt5/trades/session_trade_log.csv"にコピーする
  - 実現pips/Rを確認する
    - `PYTHONPATH=src .venv/bin/python -m millions.trade_logs --latest --summary`
  - MAE/MFEも確認する場合は、最新のM1 rates CSVを自動で使う
    - `PYTHONPATH=src .venv/bin/python -m millions.trade_logs --latest --summary --with-latest-rates`
