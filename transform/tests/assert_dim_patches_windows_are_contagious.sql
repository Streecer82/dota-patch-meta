with patches as (

    select * from {{ ref("dim_patches") }}
),

overlap_check as (

select
	patch_id,
	patch_name,
	valid_from_utc,
	valid_to_utc,
	previous_patch_id
from patches
qualify valid_to_utc is distinct from lead(valid_from_utc) over(order by valid_from_utc)

)

    select * from overlap_check