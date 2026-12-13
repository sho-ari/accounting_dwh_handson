-- tests/assert_balanced_entries.sql
-- 1行でも返れば失敗：伝票ごとに借方合計と貸方合計が一致しない
select journal_id, sum(debit) as dr, sum(credit) as cr
from {{ ref('stg_journal_lines') }}
group by journal_id
having sum(debit) <> sum(credit)
