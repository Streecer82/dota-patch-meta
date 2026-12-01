with items as ( 

	select * from {{ ref("stg_opendota__items") }}

), 

player_items as ( 

	select DISTINCT item_id from {{ ref("stg_opendota__player_final_items") }}

),

no_match as ( 

	select 
		pi.item_id
	from player_items pi
	left join items i on pi.item_id = i.item_id
	where i.item_id IS NULL

),

unknown_items as (

	select 
		item_id,
		null::varchar as item_key,
		concat('Unknown Item (ID ', item_id, ')') as item_name,
		null::integer as item_cost,
		false as is_known
	from no_match

),

known_items as ( 

	select 
		item_id,
		item_key,
		coalesce(item_name, item_key) as item_name,
		item_cost,
		true is_known
	from items

),

all_items as (

	select 
		item_id,
		item_key,
		item_name,
		item_cost,
		is_known
	from known_items 
	union all 
	select 
		item_id,
		item_key,
		item_name,
		item_cost,
		is_known
	from unknown_items

),

final as (

	select 
		*,
		coalesce(starts_with(item_key, 'recipe_'), false) as is_recipe
	from all_items

)

	select * from final