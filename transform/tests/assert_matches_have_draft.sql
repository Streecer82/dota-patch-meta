{{ config(severity='warn') }}

-- In-scope matches where OpenDota recorded no draft (picks_bans is null in the source).
-- Known: 5 matches as of 2026-12-20. Warn so the count is visible without stopping the build.
select
    m.match_id,
    m.patch_id,
    m.started_at_utc
from {{ ref('fct_matches') }} as m
where not exists (
    select 1
    from {{ ref('fct_picks_bans') }} as p
    where p.match_id = m.match_id
)