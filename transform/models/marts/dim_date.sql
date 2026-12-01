with days as (

    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('2024-08-01' as date)",
        end_date="cast(current_date + interval 1 day as date)"
    ) }}

),

calendar as ( 
    
    select 
        date_day::date as date_day,
        year(date_day) as year,
        month(date_day) as month,
        monthname(date_day) as month_name,
        dayname(date_day) as day_of_week_name,
        dayofmonth(date_day) as day_of_month,
        isodow(date_day) in (6, 7) as is_weekend,
        week(date_day) as iso_week
    from days

),

patches as ( 

    select * from {{ ref("dim_patches") }}
    
), 

final as ( 

    select
        c.*,
        p.patch_id
    from calendar c
    left join patches p on c.date_day::timestamp >= p.valid_from_utc and (c.date_day::timestamp < p.valid_to_utc or p.valid_to_utc is null)

)

select * from final