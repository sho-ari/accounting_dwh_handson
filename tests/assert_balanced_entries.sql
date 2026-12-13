-- 伝票単位で借方合計 <> 貸方合計の行があれば fail
select journal_id, sum(debit) as dr, sum(credit) as cr
from {{ ref('stg_journal_lines') }}
group by journal_id
having sum(debit) <> sum(credit)
