{{ config(tags=['needs_data']) }}
-- Exactly one patch is current. Needs real data: on an empty dim_patches there are 0 current patches.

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