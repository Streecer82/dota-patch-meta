with player_purchases as ( 

	select * from {{ ref('stg_opendota__player_purchases') }}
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

items as ( 

	select 
		item_id,
		item_key
	from {{ ref('dim_items') }}

),

joined_table as ( 

	select 
		pms.match_id,
		pms.patch_id,
		pms.date_day,
		pp.purchase_seq,
		pp.purchased_at_seconds,
		i.item_id,
		pp.item_key,
		pms.hero_id,
		pms.is_win,
		pms.player_slot
	from player_match_stats pms 
	join player_purchases pp on pms.match_id = pp.match_id and pms.player_slot = pp.player_slot
	left join items i on pp.item_key = i.item_key

),

final as ( 

	select 
		match_id,
		player_slot,
		purchase_seq,
		patch_id,
		date_day,
		hero_id,
		item_id,
		item_key,
		purchased_at_seconds,
		purchased_at_seconds/60.0 as purchased_at_minutes,
		is_win
	from joined_table

)

select * from final