with fct_purchases as ( 

	select 
		patch_id,
		count(*) as fct_purchases
	from {{ ref('fct_item_purchases') }}
	group by 1

),

rpt_purchases as ( 

	select 
		patch_id,
		sum(total_purchases) as rpt_purchases
	from {{ ref('rpt_item_patch_popularity') }}
	group by 1

)

select
	coalesce(f.patch_id,r.patch_id) as patch_id,
	coalesce(f.fct_purchases,0) as fct_purchases,
	coalesce(r.rpt_purchases,0) as rpt_purchases
from fct_purchases f
full join rpt_purchases r on f.patch_id =r.patch_id
where f.fct_purchases is distinct from r.rpt_purchases 