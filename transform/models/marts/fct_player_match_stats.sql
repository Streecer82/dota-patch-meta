with in_scope_matches as (  

	select * from {{ ref('int_matches_in_scope') }}

),

match_players as (

	select 
		match_id,
		player_slot,
		hero_id,
		account_id,
		is_radiant,
		kills,
		deaths,
		assists,
		last_hits,
		denies,
		gold_per_min,
		xp_per_min,
		net_worth,
		hero_damage,
		tower_damage,
		hero_level 
	from {{ ref('stg_opendota__match_players') }}

),

matches as (

	select 
		match_id,
		is_radiant_win
	from {{ ref('fct_matches') }}

),

joined_table as (  

	select 
		ism.match_id,
		ism.patch_id,
		ism.started_at_utc,
		m.is_radiant_win,
		mp.account_id,
		mp.assists,
		mp.deaths,
		mp.denies,
		mp.gold_per_min,
		mp.hero_damage,
		mp.hero_id,
		mp.hero_level,
		mp.is_radiant,
		mp.kills,
		mp.last_hits,
		mp.net_worth,
		mp.player_slot,
		mp.tower_damage,
		mp.xp_per_min 
	from in_scope_matches ism
	left join matches m on ism.match_id = m.match_id
	join match_players mp on ism.match_id = mp.match_id

),

final as ( 

	select 
		match_id,
		player_slot,
		patch_id,
		started_at_utc::date as date_day,
		hero_id,
		account_id,
		case 
			when is_radiant is true
			then 'radiant'
			when is_radiant is false
			then 'dire'
		end as side,
		is_radiant = is_radiant_win as is_win,
		kills,
		deaths,
		assists,
		last_hits,
		denies,
		gold_per_min,
		xp_per_min,
		net_worth,
		hero_damage,
		tower_damage,
		hero_level
	from joined_table

)

select * from final