with building_kills as ( 

	select
		patch_id,
		count(*) filter(where objective_type = 'building_kill') as building_kills
	from {{ ref('fct_match_objectives') }}
	group by 1

),

buildings_destroyed as ( 

	select 
		patch_id,
		sum(buildings_destroyed) as buildings_destroyed
	from {{ ref('fct_match_objective_summary') }}
	group by 1

)

select 
	coalesce(f.patch_id, r.patch_id) as patch_id,
	coalesce(building_kills,0) as building_kills,
	coalesce(buildings_destroyed,0) as buildings_destroyed
from building_kills f
full join buildings_destroyed r on f.patch_id = r.patch_id
where building_kills is distinct from buildings_destroyed