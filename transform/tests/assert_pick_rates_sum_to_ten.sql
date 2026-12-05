select 
	patch_id,
	sum(pick_rate) as total_pick_rate
from {{ ref('rpt_hero_patch_meta') }}
group by 1
having sum(pick_rate) not between 9.9999 and 10.0001