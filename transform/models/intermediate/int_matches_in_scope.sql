with matches as (

    select * from {{ ref('stg_opendota__matches') }}

),

league_tier as ( 

    select * from {{ ref('stg_opendota__leagues') }}
    where league_tier in ('premium', 'professional')

),

match_sample as ( 

    select match_id from {{ ref('stg_opendota__match_sample') }}
),

matches_in_scope as (

    select
        m.match_id,
        m.patch_id,
        m.started_at_utc,
        ms.match_id is not null as is_in_original_sample
    from matches m
    join league_tier l on m.league_id = l.league_id
    left join match_sample ms on m.match_id = ms.match_id
    where m.game_mode = 2 and m.patch_id >= {{ var('first_patch_in_scope') }}      -- Captains Mode only (D9); patches from first_patch_in_scope on (D4)

)

select * from matches_in_scope