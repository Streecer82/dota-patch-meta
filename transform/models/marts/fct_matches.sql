with in_scope_matches as (

	SELECT 
		*
	from {{ ref('int_matches_in_scope')}}

),

matches as ( 

	select 
		match_id,
		duration_seconds,
		radiant_team_id,
		radiant_team_name,
		dire_team_id,
		dire_team_name,
		is_radiant_win,
		radiant_score,
		dire_score,
		is_parsed,
		league_id
	from {{ ref('stg_opendota__matches')}}

),

leagues as ( 

	select 
		*
	from {{ ref('stg_opendota__leagues')}}

),

joined_table as ( 

	select 
		ism.match_id,
		ism.patch_id,
		ism.started_at_utc,
		ism.is_in_original_sample,
		m.duration_seconds,
		m.radiant_team_id,
		m.radiant_team_name,
		m.dire_team_id,
		m.dire_team_name,
		m.is_radiant_win,
		m.radiant_score,
		m.dire_score,
		m.is_parsed,
		l.league_id,
		l.league_name,
		l.league_tierr
	from in_scope_matches ism
	left join matches m on ism.match_id = m.match_id
	left join leagues l on m.league_id = l.league_id

),

final as (

	select
		match_id,
		patch_id,
		started_at_utc::date as date_day,
		started_at_utc,
		duration_seconds,
		duration_seconds/60 as duration_minutes,
		league_id,
		league_name,
		league_tier,
		radiant_team_id,
		radiant_team_name,
		dire_team_id,
		dire_team_name,
		is_radiant_win,
		case 
			when is_radiant_win is true
			then 'radiant'
			when is_radiant_win is false
			then 'dire'
		end as winning_side,
		radiant_score,
		dire_score,
		radiant_score + dire_score as total_kills,
		is_parsed,
		is_in_original_sample
	from joined_table

)

	select * from final