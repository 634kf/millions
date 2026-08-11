# プロジェクト概要
 
- FXでXAUUSD取引を通じてmillions(USD)を稼ぐプロジェクト
- Python 3.12
  - 調査、分析、評価
- MT5
  - 実際の自動売買稼働システム

# システム概要
- 低頻度・中勝率・高RR
  - 低頻度: 取引は最大で1日1度
  - 中勝率: 勝率は55~65%程度を目指す
  - 高RR: RRは1.5以上を目指す
  - 具体的な戦略は`millions/trade_strategies.md`に記載、随時更新
 
# 技術スタック
 
- パッケージ管理: uv
- 型チェック: Pylance

# 目標

- PDCAサイクルをまわす。
  - Plan: 戦略の立案・実装 (python)
  - Do: 実トレード (MT5)
  - Check: 結果の分析・評価 (python)
  - Act: 改善策の策定 (python)
