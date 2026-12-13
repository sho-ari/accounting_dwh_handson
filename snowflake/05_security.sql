-- 1) 事務所単位のロール
USE ROLE SECURITYADMIN;
CREATE ROLE IF NOT EXISTS office_of01;
GRANT ROLE office_of01 TO USER "ユーザアカウント名";
GRANT USAGE ON WAREHOUSE wh_dev TO ROLE office_of01;
GRANT USAGE ON DATABASE acct TO ROLE office_of01;
GRANT USAGE ON SCHEMA acct.marts TO ROLE office_of01;
GRANT SELECT ON ALL TABLES IN SCHEMA acct.marts TO ROLE office_of01;
GRANT SELECT ON FUTURE TABLES IN SCHEMA acct.marts TO ROLE office_of01;

-- 2) マッピングテーブルと Row Access Policy
USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;
CREATE TABLE IF NOT EXISTS acct.raw.office_access (role_name STRING, office_id STRING);
INSERT INTO acct.raw.office_access VALUES ('OFFICE_OF01', 'OF01');

CREATE ROW ACCESS POLICY IF NOT EXISTS acct.raw.office_rap
  AS (office STRING) RETURNS BOOLEAN ->
  CURRENT_ROLE() IN ('ACCOUNTADMIN', 'SYSADMIN', 'TRANSFORMER')   -- 管理系ロールは全行参照可
  OR EXISTS (SELECT 1 FROM acct.raw.office_access a
             WHERE a.role_name = CURRENT_ROLE() AND a.office_id = office);

GRANT APPLY ON ROW ACCESS POLICY acct.raw.office_rap TO ROLE transformer;

-- ポリシーは fct_trial_balance の post_hook で適用

-- 3) 確認
USE ROLE office_of01;
SELECT DISTINCT office_id FROM acct.marts.fct_trial_balance;  -- OF01 のみ

USE ROLE SYSADMIN;
SELECT DISTINCT office_id FROM acct.marts.fct_trial_balance;  -- OF01, OF02
