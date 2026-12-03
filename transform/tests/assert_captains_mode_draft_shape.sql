with matches as (

    select match_id
    from {{ ref('fct_matches') }}

),

pick_ban_counts as (

    select
       match_id,
       count(*) as total_count,
       count(*) filter(where is_pick is true) as pick_count,
       count(*) filter(where is_pick is false) as ban_count,
       count(*) filter (where is_pick and side = 'radiant')   as radiant_pick_count,
       count(*) filter (where is_pick and side = 'dire')      as dire_pick_count,
    from {{ ref('fct_picks_bans') }}
    group by match_id

)

select
    m.match_id,
    coalesce(pbc.total_count, 0)   as total_count,
    coalesce(pbc.pick_count, 0)    as pick_count,
    coalesce(pbc.ban_count, 0)     as ban_count,
    coalesce(pbc.radiant_pick_count, 0)     as radiant_pick_count,
    coalesce(pbc.dire_pick_count, 0)     as dire_pick_count
from matches m
left join pick_ban_counts pbc on m.match_id = pbc.match_id
where coalesce(pbc.pick_count, 0) <> 10
   or coalesce(pbc.ban_count, 0) > 14
   or coalesce(pbc.radiant_pick_count, 0) <> 5
   or coalesce(pbc.dire_pick_count, 0) <> 5