with patches as (

    select * from {{ ref("dim_patches") }}
    
),

current_count as (

	select
		count(*) as current_patches
	from patches
	where is_current is true
	having count(*) <> 1

)

    select * from current_count