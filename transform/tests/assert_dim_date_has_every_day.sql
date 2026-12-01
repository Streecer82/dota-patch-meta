select 
    count(*) as days_in_table
from {{ ref('dim_date') }}
having count(*) <> date_diff('day', date '2024-08-01', current_date) + 1