-- snapshots/accounts_snapshot.sql
{% snapshot accounts_snapshot %}
{{ config(target_schema='snapshots', unique_key='account_code',
          strategy='check', check_cols=['account_name', 'bs_pl']) }}
select * from {{ source('raw', 'accounts') }}
{% endsnapshot %}
