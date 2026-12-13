-- models/marts/fct_journal_lines.sql（新しく作る。stg_journal_lines はビューのまま残す）
{{ config(materialized='incremental', unique_key=['journal_id', 'line_no']) }}

select office_id, client_id, journal_id, entry_date, line_no,
       account_code, debit, credit, amount
from {{ ref('stg_journal_lines') }}
{% if is_incremental() %}
  -- 過去月の修正仕訳に備え、直近3か月は毎回読み直す（ルックバック）
  where entry_date >= dateadd(month, -3, (select max(entry_date) from {{ this }}))
{% endif %}
