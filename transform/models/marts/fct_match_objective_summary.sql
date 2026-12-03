with event_summary as (

    select
        match_id,
        min(event_at_minutes) filter (where objective_type = 'CHAT_MESSAGE_FIRSTBLOOD')       as first_blood_minute,
        min(event_at_minutes) filter (where objective_type = 'building_kill'
                                        and objective_key like '%tower%')                     as first_tower_minute,
        count(*) filter (where objective_type = 'building_kill')                              as buildings_destroyed,
        count(*) filter (where objective_type = 'CHAT_MESSAGE_ROSHAN_KILL')                   as roshan_kills,
        count(*) filter (where objective_type = 'CHAT_MESSAGE_MINIBOSS_KILL')                 as tormentor_kills
    from {{ ref('fct_match_objectives') }}
    group by match_id

),

parsed_matches as (

    select match_id, patch_id, date_day
    from {{ ref('fct_matches') }}
    where is_parsed

)

select
    pm.match_id,
    pm.patch_id,
    pm.date_day,
    es.first_blood_minute,
    es.first_tower_minute,
    coalesce(es.buildings_destroyed, 0)   as buildings_destroyed,
    coalesce(es.roshan_kills, 0)          as roshan_kills,
    coalesce(es.tormentor_kills, 0)       as tormentor_kills
from parsed_matches pm
left join event_summary es using (match_id)