with patches as ( 
	select * from {{ ref("stg_opendota__patches") }}
	
),

windows as ( 
	select
		patch_id,
		patch_name,
		released_at_utc as valid_from_utc,
		lead(released_at_utc) OVER(ORDER BY released_at_utc) as valid_to_utc,
		lag(patch_id) OVER(ORDER BY released_at_utc) as previous_patch_id
	from patches
),

 final as ( 
	select
		w.*,
		valid_to_utc is null as is_current,
		patch_id >= {{ var('first_patch_in_scope') }} as is_in_scope,
		date_diff('days', valid_from_utc, coalesce(valid_to_utc, current_timestamp at time zone 'UTC')) as days_live
	from windows w
)

	select * from final