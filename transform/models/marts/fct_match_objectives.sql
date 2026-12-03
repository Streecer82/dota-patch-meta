with objectives as ( 

	select * from {{ ref('stg_opendota__match_objectives') }}
),

matches as (

	select
		match_id,
		patch_id,
		date_day
	from {{ ref('fct_matches') }}
),

joined_table as ( 

	select 
		m.match_id,
		m.patch_id,
		m.date_day,
		o.objective_seq,
		o.player_slot,
		o.objective_type,
		o.objective_key ,
		o.event_at_seconds
	from objectives o
	join matches m on o.match_id = m.match_id
),

final as ( 

	select 
		match_id,
		objective_seq,
		patch_id,
		date_day,
		objective_type,
		event_at_seconds,
		event_at_seconds/60.0 as event_at_minutes,
		objective_key,
		player_slot,
		case 
			when player_slot between 0 and 4
			then 'radiant'
			when player_slot between 128 and 132
			then 'dire'
		end as player_side,
		case 
			when objective_type = 'building_kill' and objective_key like '%goodguys%'
			then 'radiant'
			when objective_type = 'building_kill' and objective_key like '%badguys%'
			then 'dire'
		end as building_side
	from joined_table

)

select * from final