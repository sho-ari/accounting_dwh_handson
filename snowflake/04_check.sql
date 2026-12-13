select * from acct.marts.stg_journal_lines limit 10;

select sum(balance) from acct.marts.fct_trial_balance
where client_id = 'C001' and fiscal_month = '2025-01-01';

select fiscal_month, account_name, balance as monthly_change,
       sum(balance) over (partition by client_id, account_code order by fiscal_month) as month_end_balance
from acct.marts.fct_trial_balance
where client_id = 'C001' and account_code = '1110'
order by fiscal_month;

USE ROLE SYSADMIN;
update acct.raw.journal_lines set debit = debit + 1
where journal_id = 'J000001' and line_no = 1;

update acct.raw.journal_lines set debit = debit - 1
where journal_id = 'J000001' and line_no = 1;

USE ROLE SYSADMIN;
update acct.raw.accounts set account_name = '売上' where account_code = '4110';

select account_code, account_name, dbt_valid_from, dbt_valid_to
from acct.snapshots.accounts_snapshot
where account_code = '4110' order by dbt_valid_from;

update acct.raw.accounts set account_name = '売上高' where account_code = '4110';

select count(*) from acct.marts.fct_journal_lines;

USE ROLE ACCOUNTADMIN;
select query_start_time, user_name, direct_objects_accessed
from snowflake.account_usage.access_history
order by query_start_time desc limit 20;
