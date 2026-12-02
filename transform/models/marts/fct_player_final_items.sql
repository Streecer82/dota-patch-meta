with player_final_items as ( 

	select * from {{ ref('stg_opendota__player_final_items') }}

),

player_match_stats as (  

	select 
		match_id,
		player_slot,
		is_win,
		hero_id,
		patch_id,
		date_day
	from {{ ref('fct_player_match_stats') }}

),

joined_table as ( 

	select 
		pms.match_id,
		pms.patch_id,
		pms.date_day,
		pfi.item_id,
		pfi.item_slot,
		pms.hero_id,
		pms.is_win,
		pms.player_slot
	from player_match_stats pms 
	join player_final_items pfi on pms.match_id = pfi.match_id and pms.player_slot = pfi.player_slot

),

final as ( 

	select 
		match_id,
		player_slot,
		item_slot,
		item_id,
		patch_id,
		date_day,
		hero_id,
		is_win
	from joined_table

)

select * from final