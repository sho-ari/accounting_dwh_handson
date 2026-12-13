-- 0) 準備：最初から入っている見本データから、練習用の表を作る（150万行）
USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;
CREATE SCHEMA IF NOT EXISTS acct.sandbox;
CREATE OR REPLACE TABLE acct.sandbox.orders AS
  SELECT * FROM snowflake_sample_data.tpch_sf1.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;

-- 1) ウェアハウス：大きさを一瞬で変えられる
-- 1-a) 6億行の集計。XSMALL（いちばん小さいコンロ）で実行し、かかった秒数を見る（数十秒かかることがある）
SELECT l_returnflag, l_linestatus, COUNT(*) AS cnt, SUM(l_extendedprice) AS amount
FROM snowflake_sample_data.tpch_sf100.lineitem
WHERE l_shipdate <= '1998-09-01'
GROUP BY 1, 2 ORDER BY 1, 2;
-- 1-b) 上の SELECT をそのままもう一度実行する → 一瞬で返る（結果キャッシュ。コンロは使わない）

-- 1-c) コンロを MEDIUM にして、少しだけ条件を変えた集計を実行する（キャッシュに当たらないよう日付を1日変えてある）
ALTER WAREHOUSE wh_dev SET WAREHOUSE_SIZE = 'MEDIUM';
SELECT l_returnflag, l_linestatus, COUNT(*) AS cnt, SUM(l_extendedprice) AS amount
FROM snowflake_sample_data.tpch_sf100.lineitem
WHERE l_shipdate <= '1998-08-31'
GROUP BY 1, 2 ORDER BY 1, 2;
ALTER WAREHOUSE wh_dev SET WAREHOUSE_SIZE = 'XSMALL';   -- 必ず戻す

-- 2) ゼロコピークローン：150万行の表が一瞬でコピーできる
CREATE OR REPLACE TABLE acct.sandbox.orders_dev CLONE acct.sandbox.orders;
UPDATE acct.sandbox.orders_dev SET o_comment = 'dev で書き換えた' WHERE o_orderkey = 1;
SELECT 'orders' AS tbl, o_comment FROM acct.sandbox.orders WHERE o_orderkey = 1
UNION ALL
SELECT 'orders_dev', o_comment FROM acct.sandbox.orders_dev WHERE o_orderkey = 1;   -- 元の表は変わっていない

-- 3) タイムトラベル：うっかり全行を書き換えた → 直前の姿に戻す
UPDATE acct.sandbox.orders SET o_orderstatus = 'X';                      -- 事故（WHERE を付け忘れた）
SELECT o_orderstatus, COUNT(*) FROM acct.sandbox.orders GROUP BY 1;      -- 全部 X になっている
-- 上の UPDATE の クエリID（実行した文の番号）を調べる。出てきた QUERY_ID をコピーして、下の2か所の <クエリID> に貼る
SELECT query_id, start_time, query_text
FROM TABLE(acct.information_schema.query_history_by_user(RESULT_LIMIT => 100))
WHERE query_text ILIKE 'UPDATE acct.sandbox.orders SET o_orderstatus%'
ORDER BY start_time DESC LIMIT 1;
SELECT o_orderstatus, COUNT(*)
FROM acct.sandbox.orders BEFORE(STATEMENT => '01c9052e-0305-956a-0006-0fd6000138a2') GROUP BY 1;  -- 事故の直前の姿（F・O・P）
CREATE OR REPLACE TABLE acct.sandbox.orders_restored
  CLONE acct.sandbox.orders BEFORE(STATEMENT => '01c9052e-0305-956a-0006-0fd6000138a2');
ALTER TABLE acct.sandbox.orders SWAP WITH acct.sandbox.orders_restored;  -- 中身を入れ替える
SELECT o_orderstatus, COUNT(*) FROM acct.sandbox.orders GROUP BY 1;      -- F・O・P に戻った

-- 4) UNDROP：消した表を戻す
DROP TABLE acct.sandbox.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;   -- エラーになる（表がない）
UNDROP TABLE acct.sandbox.orders;
SELECT COUNT(*) FROM acct.sandbox.orders;   -- 150万行に戻る

-- 5) 片づけ
DROP SCHEMA IF EXISTS acct.sandbox;
