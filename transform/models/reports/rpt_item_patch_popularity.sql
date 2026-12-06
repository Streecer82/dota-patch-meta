with player_match_counts as ( 

	select 
		patch_id,
		count(*) * 10 as player_matches_in_patch
	from {{ ref('fct_matches') }}
	where is_parsed is true
	group by patch_id

),

patches as ( 

	select 
		patch_id,
		patch_name,
		valid_from_utc::date as patch_start_date
	from {{ ref('dim_patches') }}
	where is_in_scope is true

),

items as ( 

	select 
		item_id,
		item_name,
		item_cost,
		is_recipe
	from {{ ref('dim_items') }}

),

summary as ( 

	select 
		patch_id,
		item_id,
		count(*) filter(where purchase_count > 0) as player_matches_bought,
		sum(purchase_count) as total_purchases,
		median(first_purchase_minute) as median_first_purchase_minute,
		count(*) filter(where is_in_final_inventory is true) as player_matches_ended_with
	from {{ ref('fct_player_match_items') }}
	group by patch_id, item_id

),

rates as ( 

	select 
		p.patch_id,
		p.patch_name,
		p.patch_start_date,
		i.item_id,
		i.item_name,
		i.item_cost,
		i.is_recipe,
		mpc.player_matches_in_patch,
		s.player_matches_bought,
		s.player_matches_bought / nullif(mpc.player_matches_in_patch,0) as purchase_rate,
		s.total_purchases,
		s.median_first_purchase_minute,
		s.player_matches_ended_with,
		s.player_matches_ended_with / nullif(mpc.player_matches_in_patch,0) as end_inventory_rate
	from patches p
	join player_match_counts mpc on p.patch_id = mpc.patch_id
	left join summary s on p.patch_id = s.patch_id
	left join items i on s.item_id = i.item_id
	where s.player_matches_bought > 0

),

final as ( 

	select 
        {{dbt_utils.generate_surrogate_key(['patch_id', 'item_id'])}} as item_patch_id,
		*,
		rank() over(partition by patch_id order by purchase_rate desc) as purchase_rank
	from rates

)

select * from final