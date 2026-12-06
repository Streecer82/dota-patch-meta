with patches as ( 

	select 
		patch_id,
		patch_name,
		valid_from_utc::date as patch_start_date,
		days_live
	from {{ ref('dim_patches') }}
	where is_in_scope is true

),

matches as ( 

	select
		patch_id,
		count(*) as matches,
		count(*) filter(where is_parsed is true) as parsed_matches,
		sum(duration_minutes) as total_duration_minutes,
		median(duration_minutes) as median_duration_minutes,
		sum(total_kills) as total_kills,
		count(*) filter (where is_radiant_win)   as radiant_wins,
	from {{ ref('fct_matches') }}
	group by patch_id

),

summary as ( 

	select 
		patch_id,
		median(first_blood_minute) as median_first_blood_minute,
		median(first_tower_minute) as median_first_tower_minute,
		sum(buildings_destroyed) as total_buildings_destroyed,
		sum(roshan_kills) as total_roshan_kills,
		sum(tormentor_kills) as total_tormentor_kills
	from {{ ref('fct_match_objective_summary')}}
	group by patch_id

),

averages as ( 

	select 
		p.patch_id,
		p.patch_name,
		p.patch_start_date,
		p.days_live,
		m.matches,
		m.parsed_matches,
		m.total_duration_minutes,
		m.total_duration_minutes / nullif(m.matches,0) as avg_duration_minutes,
		m.median_duration_minutes,
		m.total_kills,
		m.total_kills / nullif(m.matches,0) as avg_total_kills,
		m.total_kills / nullif(m.total_duration_minutes,0) as kills_per_minute,
		m.radiant_wins,
		m.radiant_wins / nullif(m.matches,0) as radiant_win_rate,
		s.median_first_blood_minute,
		s.median_first_tower_minute,
		s.total_buildings_destroyed / nullif(m.parsed_matches,0) as avg_buildings_destroyed,
		s.total_roshan_kills / nullif(m.parsed_matches,0) as avg_roshan_kills,
		s.total_tormentor_kills / nullif(m.parsed_matches,0) as avg_tormentor_kills
	from patches p
	join matches m on p.patch_id = m.patch_id
	left join summary s on p.patch_id = s.patch_id

),

final as ( 

	select 
		*,
		avg_duration_minutes - lag(avg_duration_minutes) over w as avg_duration_minutes_change,
		kills_per_minute - lag(kills_per_minute) over w as kills_per_minute_change,
		median_first_blood_minute - lag(median_first_blood_minute) over w as median_first_blood_minute_change,
		median_first_tower_minute - lag(median_first_tower_minute) over w as median_first_tower_minute_change,
		avg_buildings_destroyed - lag(avg_buildings_destroyed) over w as avg_buildings_destroyed_change,
		avg_roshan_kills - lag(avg_roshan_kills) over w as avg_roshan_kills_change,
		avg_tormentor_kills - lag(avg_tormentor_kills) over w as avg_tormentor_kills_change
	from averages
	window w as (order by patch_id)

)

select * from final