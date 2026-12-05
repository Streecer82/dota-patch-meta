with fct_count as (

    select 
patch_id,
count(*) filter(where is_pick is true) as fct_picks
from {{ ref('fct_picks_bans') }}
group by 1

),

rpt_count as (

select 
patch_id,
sum(picks) as rpt_picks
from {{ ref('rpt_hero_patch_meta') }}
group by 1

)

select
	coalesce(f.patch_id,r.patch_id) as patch_id,
	coalesce(f.fct_picks,0) as fct_picks,
	coalesce(r.rpt_picks,0) as rpt_picks
from fct_count f
full join rpt_count r on f.patch_id = r.patch_id
where f.fct_picks is distinct from r.rpt_picks