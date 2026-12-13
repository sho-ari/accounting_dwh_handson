# accounting_dwh_handson

Snowflake と dbt で構築した会計データ基盤の検証用リポジトリ。会計事務所2・顧問先5社・12か月分の仕訳データ（SQL で生成した架空データ）から、月次試算表を作成する。

## 構成
- **Snowflake**: warehouse / RBAC（TRANSFORMER に raw 読み取り・marts 書き込みのみ付与）/ 内部ステージ + COPY INTO
- **dbt Projects on Snowflake**: sources → staging（view）→ marts（table）、snapshot（勘定科目マスタ、check 戦略）、incremental（仕訳明細）
- **テスト**: 伝票単位の貸借一致（singular test）、not_null、relationships
- **運用**: Task による日次ロード → dbt build（タスクグラフ）、Alert による失敗通知
- **ガバナンス**: Row Access Policy で事務所単位に行を制御

## ディレクトリ構成
```
models/staging/   source 定義と staging モデル
models/marts/     fct_trial_balance（月次試算表）、fct_journal_lines（増分）
tests/            assert_balanced_entries.sql
snapshots/        accounts_snapshot.sql
snowflake/        DDL・権限・ロード・ポリシー・Task/Alert
```

## テスト方針
- 伝票ごとに借方合計 = 貸方合計。不一致が1件でもあれば fail
- 仕訳の account_code は勘定科目マスタに存在すること（relationships）
- journal_id、account_code は NOT NULL

## Troubleshooting
- **Task 経由の COPY INTO が失敗**（`Stage ... does not exist or not authorized`）
  手動実行では成功。Task はオーナーロールの権限のみで実行されるため、ACCOUNTADMIN 所有のステージを参照できなかった。raw スキーマのオブジェクトの OWNERSHIP を SYSADMIN に移管して解消。
- **task_history に自タスクが表示されない**
  Snowflake 管理タスクが上位を占めていた。`database_name = 'ACCT'` で絞り込み。失敗通知の Alert も同条件に変更。

## 構成図
```mermaid
flowchart LR
  src["データ源<br>会計システムの仕訳"] --> ing["取り込み<br>ADF / Informatica / Snowpipe"]
  ing --> lake["レイク<br>ADLS Gen2"]
  lake --> raw["★ Snowflake raw<br>ステージ・COPY"]
  raw --> stg["★ dbt staging<br>整える"]
  stg --> marts["★ dbt marts<br>試算表"]
  marts --> use["活用<br>BI・AI"]
  orch["オーケストレーション：★ タスク（ロード → dbt build）/ Airflow・ADF"] -.-> ing
  orch -.-> stg
  gov["ガバナンス：★ ロール・行アクセスポリシー・テスト・リネージ"] -.-> raw
  gov -.-> marts
```
★ は実際に構築した範囲

### 以前の AWS 構成との対応
| 役割 | 以前（AWS） | 今回 |
|---|---|---|
| ファイル置き場 | S3 | ADLS Gen2（今回は Snowflake の内部ステージで代用） |
| 取り込み | Firehose / Glue | ADF・Informatica / COPY INTO・Snowpipe |
| 変換 | Glue ジョブ | dbt（Snowflake の中で実行） |
| DWH | Redshift | Snowflake |
| スケジュール | EventBridge など | Snowflake のタスク / Airflow・ADF |
| 以前困ったこと | ◯◯（例：夜間バッチが長く、朝に間に合わない日があった） | ◯◯（例：ウェアハウスを処理ごとに分け、増分で作る） |
