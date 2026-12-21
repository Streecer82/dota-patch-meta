{{ config(tags=['needs_data']) }}

-- dim_date has one row per day from 2024-08-01 to today.
-- needs_data: under `dbt build --empty` the ref returns no rows, so the count can't match.
select 
    count(*) as days_in_table
from {{ ref('dim_date') }}
having count(*) <> date_diff('day', date '2024-08-01', current_date) + 1