-- 仕訳明細（incremental）
{{ config(materialized='incremental', unique_key=['journal_id', 'line_no']) }}

select office_id, client_id, journal_id, entry_date, line_no,
       account_code, debit, credit, amount
from {{ ref('stg_journal_lines') }}
{% if is_incremental() %}
  -- 過去月の修正仕訳を拾うため直近3か月を再処理
  where entry_date >= dateadd(month, -3, (select max(entry_date) from {{ this }}))
{% endif %}
