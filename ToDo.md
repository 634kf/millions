# 迷子にならないためのToDoリスト

## 2026-07-19 15:18:12

### 1. データ・コードの整理案
mt5/
  export_ticks.mq5
  export_rates.mq5

src/millions/
  settings.py
  mt5_files.py
  market_features.py
  risk_support.py

data/
  raw/mt5/ticks/
  raw/mt5/rates/
  processed/

### XAUUSD Daily Support Report(初期項目)
- 基準日:
- 対象データ期間:
- 現在価格:
- 推奨SL候補:
- 参照MAE percentile:
- 90日累積変動:
- 60日累積変動:
- 30日累積変動:
- 10日累積変動:
- 陽線率:
- 陰線率:
- 連続陽線/陰線:
- ATR:
- スプレッド中央値:
- スプレッド上位95%:

### 明日の予定
- 1. [x] CSV読み込みと型整理
- 2. [x] M1データの品質チェック
- 3. [x] 日付単位への集約
- 4. [x] entry_time / exit_time の定義
- 5. [x] 事後ラベル作成
- 6. [x] MAE/MFE計算
- 7. [x] 70〜75パーセンタイルのSL候補算出

### 次回の検証メモ
- [ ] ロングが高RR・中勝率戦略に向かない傾向が、直近90日データ特有か追加期間でも再現するか確認する
- [ ] Long/Short別に、候補SLごとの生存利益日だけで時間決済リターン中央値・平均・p75を再集計する
- [ ] 期間別（90-61日、60-31日、30-1日、10-1日）にLong/ShortのSL生存率、return_with_sl_mean、return_to_slを比較する
- [ ] Short優位仮説（売りは早く、買いはゆっくり）がXAUUSDの15:00-18:00固定時間戦略でどれだけ安定するか検証する
- [ ] 採用候補はLong/Shortを同列に扱わず、Short中心・Long見送り条件ありで再検討する

notebooks/
  daily_operation.ipynb
  research_long.ipynb
  research_short.ipynb
  strategy_health_check.ipynb
- 共通関数はモジュール化
  > 共通処理: src/millions/strategy_analysis.py [作成済み]
  > Notebook:
  >   long_research.ipynb
  >   short_research.ipynb

### 2026-07-24 方向別exit戦略の整理
- [x] Entry 15:00 / Long exit 19:00 / Short exit 18:00 の共通分析関数を `src/millions/strategy_analysis.py` に切り出す
- [x] 共通関数で分析日数90日、profitable long 35日、profitable short 47日、SL候補表がNotebook結果と一致することを確認する
- [x] `daily_operation.ipynb` を作り、CSV読み込み、品質確認、方向別サマリー、期間別トレンド、期間別LCサマリーを表示する
- [x] `daily_operation.ipynb` に実運用の判断・根拠・結果・反省の記録欄を追加する
- [x] `daily_operation.ipynb` の表示を最終整理し、日々のエントリー支援ノートとして仕上げる
- [ ] `research_long.ipynb` と `research_short.ipynb` を作り、方向別の検証スレッドを分ける
- [ ] `strategy_health_check.ipynb` を作り、直近期間ごとの戦略生存確認を行う

### 2026-07-28 次回引き継ぎ
- 1. [x] HasAnyOpenPositionForSymbol(...) を追加して、エントリー時は方向問わず建玉があれば入らない。
- 2. [x] 隠れSL決済も予定決済と同じ「結果通知/記録」経路に寄せる。
- 3. [x] Buy/SellのMagicを分けるか、少なくともコメント/メール/CSVで方向を確実に識別できるようにする。
- 4. [x] 単位をpipsに統一する
- 5. [] 直近トレードの記録をCSVで吐き出すようにして、Python側で読み込み整形して解釈する
  - 本システムの結果・反省の正本部分
    - 2層構造
      - 1層目: リアルタイム処理できる場合
      - 2層目: 事故でリアルタイム処理できない場合
    - 方針メモ
      - 決済方法ごとに記録処理を分けず、建玉が消えたことを共通完了イベントとして扱う
      - EA稼働中の通常決済は `CompleteClosedTradeIfNoPosition(...)` からCSV追記する
      - MT5停止中のハードSLなど、EAがリアルタイムに見られない決済は後で履歴から復元する
      - CSVには `close_reason` と `source` を必ず持たせる
      - 初手は `source=ea_runtime` の通常ケースを確実に作り、履歴復元は第2段階で追加する


### 2026-08-10 15:44:16 次回引き継ぎ
- [x] コマンド長すぎ問題
  - `--with-latest-rates` で最新M1 rates CSVを自動選択する
- 見やすさ・サマリ問題
  - 現状のターミナル出力は速報確認向け
    - このリポジトリで整形・csv出力まで担当、csvをgoogle drive等にもっていきgasで整形、月次サマリ等はスプレッドシートで見れるように対応する
- 表示項目の検討
  - LCにかかって完走できなかったトレードについて、定刻Exitまで保有していた場合の仮想結果も見たい
    - LCが浅すぎたのか、LC後も崩れていたのかを判断する指標にする
    - 候補: scheduled_exit_price, scheduled_exit_pips, scheduled_exit_r, lc_avoidable_flag
        