-- 0) 権限
USE ROLE ACCOUNTADMIN;
GRANT EXECUTE TASK ON ACCOUNT TO ROLE SYSADMIN;
-- dbt project のオーナーは ACCOUNTADMIN のため、SYSADMIN 所有の Task から実行できるよう USAGE を付与
GRANT USAGE ON DBT PROJECT acct.marts.acct_dwh TO ROLE SYSADMIN;

USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;

-- 1) dbt build を SQL から実行
SHOW DBT PROJECTS IN SCHEMA acct.marts;
EXECUTE DBT PROJECT acct.marts.acct_dwh ARGS = 'build';

-- 2) タスクグラフ: 06:00 JST ロード → dbt build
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

ALTER TASK acct.raw.daily_dbt_build RESUME;   -- 子タスクから RESUME
ALTER TASK acct.raw.daily_load RESUME;
EXECUTE TASK acct.raw.daily_load;             -- 手動実行

-- 3) 実行履歴
ALTER SESSION SET TIMEZONE = 'Asia/Tokyo';
SELECT name, state, error_message, scheduled_time, completed_time
FROM TABLE(acct.information_schema.task_history())
WHERE database_name = 'ACCT'
ORDER BY scheduled_time DESC LIMIT 10;

-- 失敗検知の確認用（ゼロ除算）
CREATE OR REPLACE TASK acct.raw.fail_test
  WAREHOUSE = wh_dev SCHEDULE = '60 MINUTE'
AS SELECT 1/0;
EXECUTE TASK acct.raw.fail_test;

-- cleanup
ALTER TASK acct.raw.daily_load SUSPEND;
ALTER TASK acct.raw.daily_dbt_build SUSPEND;
DROP TASK IF EXISTS acct.raw.fail_test;

-- 失敗通知（メール）
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE wh_dev;
CREATE NOTIFICATION INTEGRATION IF NOT EXISTS my_email TYPE = EMAIL ENABLED = TRUE;
-- 宛先はアカウント内ユーザーの検証済みアドレスのみ
CALL SYSTEM$SEND_EMAIL('my_email', 'ユーザメールアドレス',
  '[acct] 日次ロード失敗（テスト）', 'これはテストです。daily_load が失敗したら、このようなメールが届きます。');

-- Alert: 直近1時間の失敗タスクを検知
CREATE OR REPLACE ALERT acct.raw.load_failed
  WAREHOUSE = wh_dev
  SCHEDULE = '60 MINUTE'
  IF (EXISTS (
    SELECT 1 FROM TABLE(acct.information_schema.task_history(
      scheduled_time_range_start => DATEADD('hour', -1, CURRENT_TIMESTAMP())))
    WHERE state = 'FAILED' AND database_name = 'ACCT'))
  THEN CALL SYSTEM$SEND_EMAIL('my_email', 'ユーザメールアドレス',
    '[acct] 日次ロード失敗', '直近1時間に失敗したタスクがあります。task_history を確認してください。');

ALTER ALERT acct.raw.load_failed RESUME;
ALTER ALERT acct.raw.load_failed SUSPEND;   -- 検証後は停止（コスト抑制）
