-- 0) 時刻の表示を日本時間にする（このアカウントの初期値は米国太平洋時間。最初に1回だけ）
USE ROLE ACCOUNTADMIN;
ALTER ACCOUNT SET TIMEZONE = 'Asia/Tokyo';
SELECT CURRENT_TIMESTAMP();   -- 末尾が +0900 なら日本時間になっている

-- 1) 器を作る（コンロ・家・部屋）
USE ROLE SYSADMIN;
-- WAREHOUSE_TYPE = 'STANDARD' は消さない（書かないと、大きさを自分で決められない新しい種類 ADAPTIVE で作られる）
CREATE WAREHOUSE IF NOT EXISTS wh_dev
  WAREHOUSE_TYPE = 'STANDARD' WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;
SHOW WAREHOUSES LIKE 'WH_DEV';   -- type が STANDARD、size が X-Small、auto_suspend が 60 なら正しい
CREATE DATABASE IF NOT EXISTS acct;
CREATE SCHEMA IF NOT EXISTS acct.raw;
CREATE SCHEMA IF NOT EXISTS acct.marts;

-- 2) 合い鍵（ロール）を作って配る
USE ROLE SECURITYADMIN;
CREATE ROLE IF NOT EXISTS transformer;
GRANT ROLE transformer TO ROLE SYSADMIN;
-- 二重引用符 " " は消さない（ユーザー名に . や @ が入っていても通るようにするため）
GRANT ROLE transformer TO USER "ユーザアカウント名";
GRANT USAGE ON WAREHOUSE wh_dev TO ROLE transformer;
GRANT USAGE, CREATE SCHEMA ON DATABASE acct TO ROLE transformer;
-- marts の部屋：表やビューを作ってよい
GRANT ALL ON SCHEMA acct.marts TO ROLE transformer;
-- raw の部屋：入って、読むだけ（これから作られる表にも自動で効く）
GRANT USAGE ON SCHEMA acct.raw TO ROLE transformer;
GRANT SELECT ON ALL TABLES IN SCHEMA acct.raw TO ROLE transformer;
GRANT SELECT ON FUTURE TABLES IN SCHEMA acct.raw TO ROLE transformer;

SELECT CURRENT_TIMESTAMP();
SHOW WAREHOUSES LIKE 'WH_DEV';
SHOW GRANTS TO ROLE transformer;
