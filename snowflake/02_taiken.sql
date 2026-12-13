-- 0) サンプルデータ（TPCH SF1 orders, 150万行）を複製
USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;
CREATE SCHEMA IF NOT EXISTS acct.sandbox;
CREATE OR REPLACE TABLE acct.sandbox.orders AS
  SELECT * FROM snowflake_sample_data.tpch_sf1.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;

-- 1) warehouse のサイズ変更と結果キャッシュ
-- 1-a) TPCH SF100 lineitem（6億行）を XSMALL で集計
SELECT l_returnflag, l_linestatus, COUNT(*) AS cnt, SUM(l_extendedprice) AS amount
FROM snowflake_sample_data.tpch_sf100.lineitem
WHERE l_shipdate <= '1998-09-01'
GROUP BY 1, 2 ORDER BY 1, 2;
-- 1-b) 同一クエリを再実行 → 結果キャッシュ

-- 1-c) MEDIUM で再集計（キャッシュ回避のため条件を変更）
ALTER WAREHOUSE wh_dev SET WAREHOUSE_SIZE = 'MEDIUM';
SELECT l_returnflag, l_linestatus, COUNT(*) AS cnt, SUM(l_extendedprice) AS amount
FROM snowflake_sample_data.tpch_sf100.lineitem
WHERE l_shipdate <= '1998-08-31'
GROUP BY 1, 2 ORDER BY 1, 2;
ALTER WAREHOUSE wh_dev SET WAREHOUSE_SIZE = 'XSMALL';

-- 2) Zero-Copy Clone
CREATE OR REPLACE TABLE acct.sandbox.orders_dev CLONE acct.sandbox.orders;
UPDATE acct.sandbox.orders_dev SET o_comment = 'dev で書き換えた' WHERE o_orderkey = 1;
SELECT 'orders' AS tbl, o_comment FROM acct.sandbox.orders WHERE o_orderkey = 1
UNION ALL
SELECT 'orders_dev', o_comment FROM acct.sandbox.orders_dev WHERE o_orderkey = 1;

-- 3) Time Travel による復旧
UPDATE acct.sandbox.orders SET o_orderstatus = 'X';                      -- WHERE 句なしの誤更新
SELECT o_orderstatus, COUNT(*) FROM acct.sandbox.orders GROUP BY 1;
-- 誤更新の query_id を取得
SELECT query_id, start_time, query_text
FROM TABLE(acct.information_schema.query_history_by_user(RESULT_LIMIT => 100))
WHERE query_text ILIKE 'UPDATE acct.sandbox.orders SET o_orderstatus%'
ORDER BY start_time DESC LIMIT 1;
SELECT o_orderstatus, COUNT(*)
FROM acct.sandbox.orders BEFORE(STATEMENT => '01c9052e-0305-956a-0006-0fd6000138a2') GROUP BY 1;
CREATE OR REPLACE TABLE acct.sandbox.orders_restored
  CLONE acct.sandbox.orders BEFORE(STATEMENT => '01c9052e-0305-956a-0006-0fd6000138a2');
ALTER TABLE acct.sandbox.orders SWAP WITH acct.sandbox.orders_restored;
SELECT o_orderstatus, COUNT(*) FROM acct.sandbox.orders GROUP BY 1;

-- 4) UNDROP
DROP TABLE acct.sandbox.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;
UNDROP TABLE acct.sandbox.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;

-- 5) cleanup
DROP SCHEMA IF EXISTS acct.sandbox;
