17:37:35.155	test (USDJPY,H1)	Terminal max bars in chart: 200000
17:37:35.155	test (USDJPY,H1)	Target range: 2026.03.16 00:00:00 - 2026.07.17 23:59:59
17:37:35.155	test (USDJPY,H1)	Copy range with calendar buffer: 2026.03.02 00:00:00 - 2026.07.17 23:59:59, buffer_days=14
17:37:35.179	test (USDJPY,H1)	CopyRates copied=135578, error=0, symbol=XAUUSD, timeframe=M1, from=2026.03.02 00:00:00, to=2026.07.17 23:59:59
17:37:35.249	test (USDJPY,H1)	Fetched range: 2026.03.02 01:04:00 - 2026.07.17 23:59:00
17:37:35.249	test (USDJPY,H1)	Fetched business days: 99 / requested: 90
17:37:35.322	test (USDJPY,H1)	Export range: 2026.03.13 01:04:00 - 2026.07.17 23:59:00
17:37:35.322	test (USDJPY,H1)	Export rows: 123194
17:37:35.461	test (USDJPY,H1)	Export completed: XAUUSD_M1_90bd_2026-03-13_to_2026-07-17.csv
17:37:35.461	test (USDJPY,H1)	Rows: 123194
17:37:35.461	test (USDJPY,H1)	Path: C:\Users\msmsi\AppData\Roaming\MetaQuotes\Terminal\8122CDED2D790B4C6584F3C4DF04854D\MQL5\Files\XAUUSD_M1_90bd_2026-03-13_to_2026-07-17.csv

```python
# 実運用ノート
# strategy = short
strategy = long

if(strategy == "long"):
    # 15:00-19:00の処理
else:
		# 15:00-18:00の処理
```
```text
みたいなノートが運用ノートで、他に戦略検証ノートが必要。例えば、...なんか良い案ある？
```

```text
ギーコちゃん、トレード支援ノートはとりあえずこんなもんにして、次は
- 実際のトレード
- トレードの検証
- トレード支援ノートへのフィードバック
に入っていこう。実際のトレードなんだけど、ここは単純な買専EAと売専EAみたいな感じで良いと思うんだよね。mql5だったら俺も多少書けるから叩き台を作ってみた。これに決済報告メール機能を付けたり、多少の肉付けが必要だと思う。あと結構大事なのはトレード検証の材料をMT5の純正トレードレポートから作るか、ある程度自作しちゃうかの判断だね。トレード終了に直近トレードの記録をcsvかなんかでMT5フォルダに吐かせて、python側で読み込み整形して俺らで解釈するってのもアリだよね。
```

SESSION TRADE LOG 
==========
schema_version: 2 | source: ea_runtime | logged_at: 2025.02.18 19:00:00
trade: 2025-02-18 XAUUSD BUY | magic: 17001900 | comment: XAU BUY 1500-1900
time: entry=2025.02.18 15:00:00 | exit=2025.02.18 19:00:00 | close_reason=scheduled_exit
price: entry=2918.139 | exit=2932.656 | volume=0.05
risk: sl_pips=120.00 | risk_percent=1.00 | hidden_sl=2906.139 | hard_sl=2904.420 | hard_mult=1.14331
balance: before=1000000.00 | after=1011017.00 | profit=11017.00 | profit_percent=1.1017
tickets: position_id=2 | entry_deal=2 | exit_deal=3
csv_row: 2,2025.02.18 19:00:00,2025-02-18,XAUUSD,BUY,17001900,XAU BUY 1500-1900,2025.02.18 15:00:00,2025.02.18 19:00:00,2918.13900,2932.65600,0.05,120.00,1.00,2906.13900,2904.42000,1.14331,scheduled_exit,1000000.00,1011017.00,11017.00,1.1017,2,2,3,ea_runtime
=======================================
