-- models/staging/stg_journal_lines.sql
select
    office_id,
    client_id,
    journal_id,
    entry_date,
    line_no,
    account_code,
    debit,
    credit,
    debit - credit as amount
from {{ source('raw', 'journal_lines') }}
