with in_scope_patches as (

    select patch_id
    from {{ ref('dim_patches') }}
    where is_in_scope and not is_current

),

match_counts as (

    select patch_id, count(*) as match_count
    from {{ ref('fct_matches') }}
    group by patch_id

)

select
    p.patch_id,
    coalesce(m.match_count, 0) as match_count
from in_scope_patches p
left join match_counts m using (patch_id)
where coalesce(m.match_count, 0) < 2000