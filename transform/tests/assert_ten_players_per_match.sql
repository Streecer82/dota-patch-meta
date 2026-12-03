with matches as (

    select match_id
    from {{ ref('fct_matches') }}

),

player_counts as (

    select
        match_id,
        count(*)                                   as player_count,
        count(*) filter (where side = 'radiant')   as radiant_player_count,
        count(*) filter (where side = 'dire')      as dire_player_count
    from {{ ref('fct_player_match_stats') }}
    group by match_id

)

select
    m.match_id,
    coalesce(pc.player_count, 0)            as player_count,
    coalesce(pc.radiant_player_count, 0)    as radiant_player_count,
    coalesce(pc.dire_player_count, 0)       as dire_player_count
from matches m
left join player_counts pc on m.match_id = pc.match_id
where coalesce(pc.player_count, 0) <> 10
   or coalesce(pc.radiant_player_count, 0) <> 5
   or coalesce(pc.dire_player_count, 0) <> 5