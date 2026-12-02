with in_scope_matches as (  

	select * from {{ ref('int_matches_in_scope') }}

),

pick_bans as (

	select 
		match_id,
		pick_ban_order,
		hero_id,
		is_pick,
		side
	from {{ ref('stg_opendota__match_picks_bans') }}

),

matches as ( 

	select 
		match_id,
		winning_side
	from{{ ref('fct_matches')}}

),

joined_table as ( 

	select 
		ims.match_id,
		ims.patch_id,
		ims.started_at_utc,
		m.winning_side,
		pb.hero_id,
		pb.is_pick,
		pb.pick_ban_order,
		pb.side
	from in_scope_matches ims
	join pick_bans pb on ims.match_id = pb.match_id
	left join matches m on ims.match_id = m.match_id

),

final as ( 

	select 
		match_id,
		pick_ban_order,
		patch_id,
		started_at_utc::date as date_day,
		hero_id,
		side,
		is_pick,
		side = winning_side as is_win
	from joined_table

)

select * from final