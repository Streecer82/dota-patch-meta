with purchase_summary as (

    select match_id, player_slot, item_id,
           count(*)                    as purchase_count,
           min(purchased_at_minutes)   as first_purchase_minute
    from {{ ref('fct_item_purchases') }}
    group by all

),

final_item_summary as (

    select distinct match_id, player_slot, item_id
    from {{ ref('fct_player_final_items') }}

),

player_items as (

    select
        coalesce(ps.match_id, fi.match_id)         as match_id,
        coalesce(ps.player_slot, fi.player_slot)   as player_slot,
        coalesce(ps.item_id, fi.item_id)           as item_id,
        coalesce(ps.purchase_count, 0)             as purchase_count,
        ps.first_purchase_minute,
        fi.item_id is not null                     as is_in_final_inventory
    from purchase_summary ps
    full outer join final_item_summary fi
        on  ps.match_id    = fi.match_id
        and ps.player_slot = fi.player_slot
        and ps.item_id     = fi.item_id

),

players as (

    select p.match_id, p.player_slot, p.patch_id, p.date_day, p.hero_id, p.is_win
    from {{ ref('fct_player_match_stats') }} p
    inner join {{ ref('fct_matches') }} m using (match_id)
    where m.is_parsed
    
)

select
    {{ dbt_utils.generate_surrogate_key(['pi.match_id', 'pi.player_slot', 'pi.item_id']) }}
                                as player_match_item_id,
    pi.match_id,
    pi.player_slot,
    pi.item_id,
    pl.patch_id,
    pl.date_day,
    pl.hero_id,
    pl.is_win,
    pi.purchase_count,
    pi.first_purchase_minute,
    pi.is_in_final_inventory
from player_items pi
inner join players pl
    on  pi.match_id    = pl.match_id
    and pi.player_slot = pl.player_slot