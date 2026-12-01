with heroes as (

    select * from {{ ref("stg_opendota__heroes") }}
    
),

attributes as ( 

    select
        hero_id,
        hero_name,
        hero_internal_name,
        case 
            when primary_attribute = 'str'
            then 'Strength'
            when primary_attribute = 'agi'
            then 'Agility'
            when primary_attribute = 'int'
            then 'Intelligence'
            when primary_attribute = 'all'
            then 'Universal'
        end as primary_attribute,
        attack_type
    from heroes
    
)

    select * from attributes