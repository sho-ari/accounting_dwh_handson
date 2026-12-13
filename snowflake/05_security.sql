-- 1) 事務所 OF01 用のロールを作り、自分に渡す
USE ROLE SECURITYADMIN;
CREATE ROLE IF NOT EXISTS office_of01;
GRANT ROLE office_of01 TO USER "ユーザアカウント名";
GRANT USAGE ON WAREHOUSE wh_dev TO ROLE office_of01;
GRANT USAGE ON DATABASE acct TO ROLE office_of01;
GRANT USAGE ON SCHEMA acct.marts TO ROLE office_of01;
GRANT SELECT ON ALL TABLES IN SCHEMA acct.marts TO ROLE office_of01;
GRANT SELECT ON FUTURE TABLES IN SCHEMA acct.marts TO ROLE office_of01;

-- 2) 対応表とポリシーを作り、dbt のロールに「このポリシーを貼ってよい」という権限を渡す
USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;
CREATE TABLE IF NOT EXISTS acct.raw.office_access (role_name STRING, office_id STRING);
INSERT INTO acct.raw.office_access VALUES ('OFFICE_OF01', 'OF01');

CREATE ROW ACCESS POLICY IF NOT EXISTS acct.raw.office_rap
  AS (office STRING) RETURNS BOOLEAN ->
  CURRENT_ROLE() IN ('ACCOUNTADMIN', 'SYSADMIN', 'TRANSFORMER')   -- 基盤を作る側は全部見える
  OR EXISTS (SELECT 1 FROM acct.raw.office_access a
             WHERE a.role_name = CURRENT_ROLE() AND a.office_id = office);

GRANT APPLY ON ROW ACCESS POLICY acct.raw.office_rap TO ROLE transformer;

-- ここで dbt の fct_trial_balance.sql の先頭に post_hook の1行を足し、実行する（手順 4〜5）

-- 3) 確かめる
USE ROLE office_of01;
SELECT DISTINCT office_id FROM acct.marts.fct_trial_balance;  -- OF01 だけが見える

USE ROLE SYSADMIN;
SELECT DISTINCT office_id FROM acct.marts.fct_trial_balance;  -- OF01 と OF02 が見える
