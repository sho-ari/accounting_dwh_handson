USE ROLE SYSADMIN;
USE WAREHOUSE wh_dev;

-- 1) CSV の読み方（ファイル形式）と、玄関（ステージ）を作る
CREATE OR REPLACE FILE FORMAT acct.raw.csv_ff
  TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"';
CREATE STAGE IF NOT EXISTS acct.raw.landing
  FILE_FORMAT = (FORMAT_NAME = 'acct.raw.csv_ff')
  DIRECTORY = (ENABLE = TRUE)
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');

-- 2) 会計システムの代わりに、架空の仕訳を作る
--    事務所2つ・顧問先5社・12か月・1社1か月あたり30伝票。1伝票は借方と貸方の2行
CREATE OR REPLACE TABLE acct.raw.gen_journal_lines AS
WITH clients AS (
  SELECT * FROM (VALUES ('OF01','C001'), ('OF01','C002'), ('OF01','C003'),
                        ('OF02','C004'), ('OF02','C005')) AS t(office_id, client_id)
), months AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS m FROM TABLE(GENERATOR(ROWCOUNT => 12))
), nums AS (
  SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS k FROM TABLE(GENERATOR(ROWCOUNT => 30))
), pairs AS (   -- 借方と貸方の組み合わせ（売上計上、仕入計上、給与支払、家賃支払、入金、支払）
  SELECT * FROM (VALUES (0,'1310','4110'), (1,'5110','2110'), (2,'6110','1110'),
                        (3,'6210','1110'), (4,'1110','1310'), (5,'2110','1110')) AS t(pid, dr, cr)
), vouchers AS (
  SELECT c.office_id, c.client_id,
         'J' || LPAD(TO_VARCHAR(ROW_NUMBER() OVER (ORDER BY c.client_id, m.m, n.k)), 6, '0') AS journal_id,
         DATE_FROM_PARTS(2025, m.m, MOD(ABS(HASH(c.client_id, m.m, n.k, 'day')), 28) + 1) AS entry_date,
         MOD(ABS(HASH(c.client_id, m.m, n.k, 'pair')), 6) AS pid,
         (MOD(ABS(HASH(c.client_id, m.m, n.k, 'amt')), 500) + 1) * 1000 AS amt
  FROM clients c CROSS JOIN months m CROSS JOIN nums n
)
SELECT v.office_id, v.client_id, v.journal_id, v.entry_date,
       1 AS line_no, p.dr AS account_code, v.amt AS debit, 0 AS credit
FROM vouchers v JOIN pairs p ON p.pid = v.pid
UNION ALL
SELECT v.office_id, v.client_id, v.journal_id, v.entry_date,
       2, p.cr, 0, v.amt
FROM vouchers v JOIN pairs p ON p.pid = v.pid;

CREATE OR REPLACE TABLE acct.raw.gen_accounts AS
SELECT * FROM (VALUES ('1110','現金','BS'), ('1310','売掛金','BS'), ('2110','買掛金','BS'),
                      ('4110','売上高','PL'), ('5110','仕入高','PL'),
                      ('6110','給料手当','PL'), ('6210','地代家賃','PL')) AS t(account_code, account_name, bs_pl);

-- 3) CSV ファイルにして玄関に置く（本番では ADF や Informatica が、ADLS にファイルを置く所に当たる）
COPY INTO @acct.raw.landing/journal_lines.csv.gz FROM acct.raw.gen_journal_lines
  FILE_FORMAT = (TYPE = CSV FIELD_OPTIONALLY_ENCLOSED_BY = '"' COMPRESSION = GZIP)
  HEADER = TRUE SINGLE = TRUE OVERWRITE = TRUE;
COPY INTO @acct.raw.landing/accounts.csv.gz FROM acct.raw.gen_accounts
  FILE_FORMAT = (TYPE = CSV FIELD_OPTIONALLY_ENCLOSED_BY = '"' COMPRESSION = GZIP)
  HEADER = TRUE SINGLE = TRUE OVERWRITE = TRUE;
DROP TABLE acct.raw.gen_journal_lines;
DROP TABLE acct.raw.gen_accounts;
LIST @acct.raw.landing;   -- 2つのファイル名が出れば、荷物は玄関に届いている

-- 4) 棚（テーブル）を作り、玄関のファイルを読み込む
CREATE OR REPLACE TABLE acct.raw.journal_lines (
  office_id STRING, client_id STRING, journal_id STRING, entry_date DATE,
  line_no INT, account_code STRING, debit NUMBER(18,0), credit NUMBER(18,0)
);
CREATE OR REPLACE TABLE acct.raw.accounts (
  account_code STRING, account_name STRING, bs_pl STRING
);
COPY INTO acct.raw.journal_lines FROM @acct.raw.landing/journal_lines.csv.gz;
COPY INTO acct.raw.accounts      FROM @acct.raw.landing/accounts.csv.gz;

-- 5) 確かめる：5社それぞれ 720 行（合計 3,600 行）
SELECT office_id, client_id, COUNT(*) AS line_count
FROM acct.raw.journal_lines GROUP BY ALL ORDER BY 1, 2;

SELECT SUM(debit) AS debit_total, SUM(credit) AS credit_total FROM acct.raw.journal_lines;
