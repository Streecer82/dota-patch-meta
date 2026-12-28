with heroes as ( 

	select * from {{ ref('dim_heroes') }}
),

in_scope_patches as ( 

	select 
		patch_id,
		patch_name,
		valid_from_utc::date as patch_start_date
	from {{ ref('dim_patches') }}
	where is_in_scope is true
),

base_grain as ( 

	select 
		h.hero_id,
		h.hero_name,
		isp.patch_id,
		isp.patch_name,
		isp.patch_start_date
	from heroes h
	cross join in_scope_patches isp
),

totals as ( 

	select
		patch_id,
		hero_id,
		count(*) as player_matches,
		sum(kills) as total_kills,
		sum(deaths) as total_deaths,
		sum(assists) as total_assists,
		sum(gold_per_min) as total_gold_per_min,
		sum(xp_per_min) as total_xp_per_min,
		sum(last_hits) as total_last_hits,
		sum(net_worth) as total_net_worth,
		sum(hero_damage) as total_hero_damage,
		sum(tower_damage) as total_tower_damage
	from {{ ref('fct_player_match_stats') }}
	group by patch_id,hero_id
),

averages as ( 

	select 
		bg.*,
		coalesce(t.player_matches,0) as player_matches,
		coalesce(t.total_kills,0) as total_kills,
		coalesce(t.total_deaths,0) as total_deaths,
		coalesce(t.total_assists,0) as total_assists,
		coalesce(t.total_gold_per_min,0) as total_gold_per_min,
		coalesce(t.total_xp_per_min,0) as total_xp_per_min,
		coalesce(t.total_last_hits,0) as total_last_hits,
		coalesce(t.total_net_worth,0) as total_net_worth,
		coalesce(t.total_hero_damage,0) as total_hero_damage,
		coalesce(t.total_tower_damage,0) as total_tower_damage,
		t.total_kills/nullif(t.player_matches,0) as avg_kills,
		t.total_deaths/nullif(t.player_matches,0) as avg_deaths,
		t.total_assists/nullif(t.player_matches,0) as avg_assists,
		t.total_gold_per_min/nullif(t.player_matches,0) as avg_gold_per_min,
		t.total_xp_per_min/nullif(t.player_matches,0) as avg_xp_per_min,
		t.total_last_hits/nullif(t.player_matches,0) as avg_last_hits,
		t.total_net_worth/nullif(t.player_matches,0) as avg_net_worth,
		t.total_hero_damage/nullif(t.player_matches,0) as avg_hero_damage,
		t.total_tower_damage/nullif(t.player_matches,0) as avg_tower_damage,
		(t.total_kills + t.total_assists) / nullif(t.total_deaths,0) as kda,
		coalesce(t.player_matches,0) >= {{ var('min_reliable_picks') }} as is_reliable
	from base_grain bg
	left join totals t on bg.patch_id = t.patch_id and bg.hero_id = t.hero_id

),

final as ( 

	select 
        {{ dbt_utils.generate_surrogate_key(['patch_id', 'hero_id']) }} as hero_patch_id,
		patch_id,
		patch_name,
		patch_start_date,
		hero_id,
		hero_name,
		player_matches,
		total_kills,
		total_deaths,
		total_assists,
		total_gold_per_min,
		total_xp_per_min,
		total_last_hits,
		total_net_worth,
		total_hero_damage,
		total_tower_damage,
		avg_kills,
		avg_deaths,
		avg_assists,
		avg_gold_per_min,
		avg_xp_per_min,
		avg_last_hits,
		avg_net_worth,
		avg_hero_damage,
		avg_tower_damage,
		kda,
		is_reliable,
		case 
			when is_reliable is true and lag(is_reliable) over(w) is true
			then avg_kills - lag(avg_kills) over(w)
		end as avg_kills_change,
		case 
			when is_reliable is true and lag(is_reliable) over(w) is true
			then avg_deaths - lag(avg_deaths) over(w)
		end as avg_deaths_change,
		case 
			when is_reliable is true and lag(is_reliable) over(w) is true
			then avg_assists - lag(avg_assists) over(w)
		end as avg_assists_change,
		case 
			when is_reliable is true and lag(is_reliable) over(w) is true
			then avg_gold_per_min - lag(avg_gold_per_min) over(w)
		end as avg_gold_per_min_change,
		case 
			when is_reliable is true and lag(is_reliable) over(w) is true
			then kda - lag(kda) over(w)
		end as kda_change
	from averages
	window w as (partition by hero_id order by patch_id)

)

select * from final