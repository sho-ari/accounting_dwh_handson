# accounting_dwh_handson

# 会計データ基盤ハンズオン（Snowflake × dbt）

架空の会計事務所2つ・顧問先5社・12か月分の仕訳データから、月次試算表を作る学習用のデータ基盤です。
データはすべて SQL で生成した架空のものです。実務の成果物ではなく、学習と検証のために作りました。

## 何を作ったか
- Snowflake：ウェアハウス、ロール（最小権限）、ステージからのロード（COPY INTO）
- dbt（dbt Projects on Snowflake）：sources → staging（ビュー）→ marts（表）、スナップショット、増分モデル
- 品質：貸借一致テスト、not_null、参照整合性テスト
- 運用とガバナンス：タスクによる日次ロードと dbt build の定期実行、失敗通知、行アクセスポリシー

## 構成図
（このあと追加）

## フォルダの見方
- `models/` dbt のモデル（staging、marts）
- `tests/` 貸借一致テスト
- `snapshots/` 勘定科目マスタの履歴
- `snowflake/` Snowflake 側の SQL（権限、データ生成とロード、行アクセスポリシー、タスクと通知）

## テストの考え方
- 仕訳は伝票ごとに借方合計＝貸方合計。1件でも合わなければ失敗にする（`tests/assert_balanced_entries.sql`）
- 仕訳の科目コードは、必ず科目マスタに存在する（`models/staging/_stg.yml` の relationships）。仕訳IDと科目コードは空を許さない（not_null）

## 実際に動かして分かったこと
- タスクは持ち主のロールの権限だけで動く。手で実行すると通る COPY INTO が、タスクからはステージを読めずに失敗した（`Stage ... does not exist or not authorized`）。error_message から、ステージの持ち主が別のロールだったと切り分け、RAW のオブジェクトの持ち主を SYSADMIN にそろえて解決した。AWS で Lambda の実行ロールの権限不足に当たったのと同じ構造。
- task_history を新しい順に見ると、Snowflake が自動で動かす管理用タスクが混ざり、自分のタスクが見えなかった。`database_name` で絞って確認し、失敗通知のアラートも同じ条件で絞った。
- ロードのあとに dbt build を続けて動かすタスクグラフ（DAILY_LOAD → DAILY_DBT_BUILD）を組み、手動実行で両方が成功するのを task_history で確認した。

## データモデル
（12/20 に追加）

## 設計判断
（12/20 に追加）
