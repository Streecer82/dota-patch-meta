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

match_counts as ( 

	select
		patch_id,
		count(distinct match_id) as matches_in_patch
	from {{ ref('fct_picks_bans') }}
	group by patch_id

),

draft_counts as ( 

	select 
		patch_id,
		hero_id,
		count(*) filter(where is_pick is true) as picks,
		count(*) filter(where is_pick is false) as bans,
		count(*) filter(where is_pick is true and is_win is true) as wins
	from {{ ref('fct_picks_bans') }}
	group by patch_id, hero_id

),

counts as ( 

	select
		bg.patch_id,
		bg.patch_name,
		bg.patch_start_date,
		bg.hero_id,
		bg.hero_name,
		mc.matches_in_patch,
		coalesce(dc.picks,0) as picks,
		coalesce(dc.bans,0) as bans,
		coalesce(dc.wins,0) as wins,
		coalesce(dc.picks,0) + coalesce(dc.bans,0) as contests
	from base_grain bg
	join match_counts mc on bg.patch_id = mc.patch_id
	left join draft_counts dc on bg.patch_id = dc.patch_id and bg.hero_id = dc.hero_id

),

rates as ( 

	select 
		*,
		picks/nullif(matches_in_patch,0) as pick_rate,
		bans/nullif(matches_in_patch,0) as ban_rate,
		contests/nullif(matches_in_patch,0) as contest_rate,
		wins/nullif(picks,0) as win_rate,
		picks >= {{ var('min_reliable_picks') }} as is_reliable
	from counts

),

final as ( 

	select
        {{ dbt_utils.generate_surrogate_key(['patch_id', 'hero_id']) }} as hero_patch_id,
		patch_id,
		patch_name,
		patch_start_date,
		hero_id,
		hero_name,
		matches_in_patch,
		picks,
		bans,
		contests,
		pick_rate,
		ban_rate,
		contest_rate,
		wins,
		win_rate,
		is_reliable,
		lag(picks) over(partition by hero_id order by patch_id) as pick_previous_patch,
		pick_rate - lag(pick_rate) over(partition by hero_id order by patch_id) as pick_rate_change,
		ban_rate - lag(ban_rate) over(partition by hero_id order by patch_id) as ban_rate_change,
		contest_rate - lag(contest_rate) over(partition by hero_id order by patch_id) as contest_rate_change,
		case 
			when is_reliable is true and lag(is_reliable) over(partition by hero_id order by patch_id) is true
			then win_rate - lag(win_rate) over(partition by hero_id order by patch_id) 
		end as win_rate_change,
		rank() over(partition by patch_id order by contest_rate desc) as contest_rank
	from rates

)

select * from final