-- 0) 許可を渡す（最初の1回だけ）
USE ROLE ACCOUNTADMIN;
-- タスクを動かしてよい、という許可を SYSADMIN に
GRANT EXECUTE TASK ON ACCOUNT TO ROLE SYSADMIN;
-- デプロイ した dbt プロジェクトの持ち主は ACCOUNTADMIN になる。タスク（SYSADMIN の持ち物）から呼べるように、使う許可を渡す
-- （これが無いと、タスクが「does not exist or not authorized」で失敗する）
GRANT USAGE ON DBT PROJECT acct.marts.acct_dwh TO ROLE SYSADMIN;

USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;

-- 1) デプロイした dbt プロジェクトを、SQL から1回動かす（build ＝ モデル・スナップショット・テストを順に全部）
SHOW DBT PROJECTS IN SCHEMA acct.marts;
EXECUTE DBT PROJECT acct.marts.acct_dwh ARGS = 'build';

-- 2) 毎朝6時（日本時間）にロードし、終わったら続けて dbt build を動かす（タスクグラフ）
CREATE OR REPLACE TASK acct.raw.daily_load
  WAREHOUSE = wh_dev
  SCHEDULE = 'USING CRON 0 6 * * * Asia/Tokyo'
  SUSPEND_TASK_AFTER_NUM_FAILURES = 3
AS
  COPY INTO acct.raw.journal_lines FROM @acct.raw.landing PATTERN = '.*journal_lines.*';

CREATE OR REPLACE TASK acct.raw.daily_dbt_build
  WAREHOUSE = wh_dev
  AFTER acct.raw.daily_load
AS
  EXECUTE DBT PROJECT acct.marts.acct_dwh ARGS = 'build';

ALTER TASK acct.raw.daily_dbt_build RESUME;   -- 子（あとに動く方）から先に動かせる状態にする
ALTER TASK acct.raw.daily_load RESUME;        -- 親。作成直後は停止状態
EXECUTE TASK acct.raw.daily_load;             -- 6時を待たずに、手動で1回動かす

-- 3) 履歴を見る（2分ほど待ってから）。時刻を日本時間で出すため、最初の1文も実行する
ALTER SESSION SET TIMEZONE = 'Asia/Tokyo';
SELECT name, state, error_message, scheduled_time, completed_time
FROM TABLE(acct.information_schema.task_history())
WHERE database_name = 'ACCT'
ORDER BY scheduled_time DESC LIMIT 10;

-- わざと失敗するタスク（余裕があれば）：0 で割るので必ず失敗する
CREATE OR REPLACE TASK acct.raw.fail_test
  WAREHOUSE = wh_dev SCHEDULE = '60 MINUTE'
AS SELECT 1/0;
EXECUTE TASK acct.raw.fail_test;         -- 1分ほど待って、3) の SELECT をもう一度実行する

-- 片づけ：練習が終わったら止める・消す
ALTER TASK acct.raw.daily_load SUSPEND;
ALTER TASK acct.raw.daily_dbt_build SUSPEND;
DROP TASK IF EXISTS acct.raw.fail_test;

-- 失敗をメールで知らせる
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE wh_dev;
CREATE NOTIFICATION INTEGRATION IF NOT EXISTS my_email TYPE = EMAIL ENABLED = TRUE;
-- 宛先は、この Snowflake アカウントのユーザーの「確認済み」メールアドレスに限られます
CALL SYSTEM$SEND_EMAIL('my_email', 'ユーザメールアドレス',
  '[acct] 日次ロード失敗（テスト）', 'これはテストです。daily_load が失敗したら、このようなメールが届きます。');

-- 失敗を検知して通知するアラート（1時間おきに確認）
CREATE OR REPLACE ALERT acct.raw.load_failed
  WAREHOUSE = wh_dev
  SCHEDULE = '60 MINUTE'
  IF (EXISTS (
    SELECT 1 FROM TABLE(acct.information_schema.task_history(
      scheduled_time_range_start => DATEADD('hour', -1, CURRENT_TIMESTAMP())))
    WHERE state = 'FAILED' AND database_name = 'ACCT'))
  THEN CALL SYSTEM$SEND_EMAIL('my_email', 'ユーザメールアドレス',
    '[acct] 日次ロード失敗', '直近1時間に失敗したタスクがあります。task_history を確認してください。');

ALTER ALERT acct.raw.load_failed RESUME;    -- 見回りを始める
ALTER ALERT acct.raw.load_failed SUSPEND;   -- 練習なので、すぐ止める（動かし続けると費用がかかる）
