-- models/marts/fct_trial_balance.sql

{{ config(post_hook="alter table {{ this }} add row access policy acct.raw.office_rap on (office_id)") }}

select
    j.office_id,
    j.client_id,
    date_trunc('month', j.entry_date) as fiscal_month,
    j.account_code,
    a.account_name,
    a.bs_pl,
    sum(j.debit)  as debit_total,
    sum(j.credit) as credit_total,
    sum(j.amount) as balance
from {{ ref('stg_journal_lines') }} j
left join {{ source('raw', 'accounts') }} a using (account_code)
group by all
