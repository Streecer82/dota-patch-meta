with sample_matches as (

    select * from {{ ref('stg_opendota__match_sample') }}

),

matches as (

    select * from {{ ref('stg_opendota__matches') }}

),

matches_in_scope as (

    select
        s.match_id,
        s.patch_id,
        s.started_at_utc
    from sample_matches s
    inner join matches m
        on s.match_id = m.match_id
    where m.game_mode = 2       -- Captains Mode only (D9)

)

select * from matches_in_scope