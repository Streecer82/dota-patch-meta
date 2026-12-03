{{ config(severity='warn') }}

with matches as ( 

	select * from {{ ref('fct_matches') }}

   ),

team_kills as ( 

	select 
		match_id,
		side,
		sum(kills) as team_kills
	from {{ ref('fct_player_match_stats') }}
	group by match_id, side

),

team_scores as (

	select 
		m.match_id,
		side,
		case 
			when side = 'radiant'
			then coalesce(m.radiant_score,0)
			when side = 'dire'
			then coalesce(m.dire_score,0)
		end as team_score,
		tk.team_kills as team_kills
	from matches m
	left join team_kills tk on m.match_id = tk.match_id

)

	select 
		match_id,
		side,
		team_score,
		team_kills
	from team_scores 
	where team_kills > team_score