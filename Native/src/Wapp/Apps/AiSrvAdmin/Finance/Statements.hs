{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Finance.Statements where
import Data.Int (Int32,Int64)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- Budget month is independent of the rolling allocation window. All reads use
-- one statement snapshot. Currency totals are never combined or converted.
financeStmt :: Statement (Int32,Text,Text) Text
financeStmt = [TH.singletonStatement|
  with
    clock as (
      select statement_timestamp() as as_of,$1::int4 as hours,$2::text as dimension,
        case when $3::text='' then date_trunc('month',statement_timestamp() at time zone 'UTC')::date
          else ($3::text)::date end as month_start,
        current_setting('TimeZone') as legacy_tz
    )
  , bounds as (
      select c.*,as_of-hours*interval '1 hour' as start_at,
        month_start::timestamp at time zone 'UTC' as month_lo,
        (month_start+interval '1 month') at time zone 'UTC' as month_hi
      from clock c
    )
  , inv as (
      select v.* from ais_admin_cost_observation v cross join bounds b
      where v.submitted>=least(b.start_at,b.month_lo)
    )
  , sc as (
      select s.request_id,s.account_fk as consumer_id,a.name::text as consumer_name,s.created_at as submitted,
        coalesce(nullif(btrim(s.resource_snapshot->>'provider'),''),'Unattributed') as provider_name,
        case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then 'snapshot' else 'unknown' end as provider_basis,
        case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then coalesce(nullif(s.resource_snapshot->>'providerId',''),btrim(s.resource_snapshot->>'provider')) else '' end as provider_key,
        coalesce(nullif(s.resource_snapshot->>'modelId',''),'') as model_key,
        coalesce(nullif(concat_ws(' / ',nullif(s.resource_snapshot->>'developer',''),nullif(s.resource_snapshot->>'model',''),nullif(s.resource_snapshot->>'revision','')),''),'Unattributed model') as model_name,
        coalesce(nullif(s.resource_snapshot->>'deploymentId',''),'') as deployment_key,
        case when nullif(s.resource_snapshot->>'deploymentId','') is null and nullif(s.resource_snapshot->>'wireModel','') is null then 'Unattributed deployment' else coalesce(nullif(concat_ws(' / ',nullif(s.resource_snapshot->>'provider',''),nullif(s.resource_snapshot->>'wireModel',''),nullif(s.resource_snapshot->>'protocol',''),nullif(s.resource_snapshot->>'region','')),''),s.resource_snapshot->>'deploymentId','Unattributed deployment') end as deployment_name
      from sc_structured_request s join account a on a.uid=s.account_fk cross join bounds b
      where s.created_at>=least(b.start_at,b.month_lo) and s.created_at<b.as_of
    )
  , cohort as (
      select i.consumer_id,i.consumer_name,i.submitted,i.provider_key,i.provider_name,i.provider_basis,
        i.model_key,i.model_name,i.deployment_key,i.deployment_name,'invocation'::text as ledger,
        i.input_tokens,i.output_tokens,i.elapsed_ms,i.currency,i.estimate
      from inv i cross join bounds b where i.submitted>=b.start_at
      union all
      select s.consumer_id,s.consumer_name,s.submitted,s.provider_key,s.provider_name,s.provider_basis,
        s.model_key,s.model_name,s.deployment_key,s.deployment_name,'structured',
        null::bigint,null::bigint,null::numeric,null::text,null::numeric
      from sc s cross join bounds b where s.submitted>=b.start_at
    )
  , dimensions as (
      select c.*,
        case b.dimension when 'consumer' then c.consumer_id::text when 'provider' then c.provider_key
          when 'model' then c.model_key else c.deployment_key end as group_id,
        case b.dimension when 'consumer' then c.consumer_name when 'provider' then c.provider_name
          when 'model' then c.model_name else c.deployment_name end as label,
        case b.dimension when 'consumer' then 'account_identity' when 'provider' then c.provider_basis
          when 'model' then case when c.model_key<>'' then 'snapshot' when c.model_name<>'Unattributed model' then 'snapshot_label' else 'unknown' end
          else case when c.deployment_key<>'' then 'snapshot' when c.deployment_name<>'Unattributed deployment' then 'snapshot_label' else 'unknown' end end as basis,
        date_trunc(case when b.hours<=24 then 'hour' else 'day' end,c.submitted at time zone 'UTC') as bucket
      from cohort c cross join bounds b
    )
  , allocation_groups as (
      select group_id,label,basis,count(*) filter (where ledger='invocation') as inv_count,
        count(*) filter (where ledger='structured') as sc_count,count(*) filter (where ledger='invocation' and estimate is null) as unpriced,
        count(input_tokens) as input_known,sum(input_tokens) as input_total,
        count(output_tokens) as output_known,sum(output_tokens) as output_total,
        count(elapsed_ms) as elapsed_known,round(avg(elapsed_ms),2) as elapsed_avg
      from dimensions group by group_id,label,basis
    )
  , group_costs as (
      select group_id,label,basis,currency,count(*) as priced,sum(estimate) as amount
      from dimensions where estimate is not null group by group_id,label,basis,currency
    )
  , buckets as (
      select bucket,count(*) filter (where ledger='invocation') as inv_count,
        count(*) filter (where ledger='structured') as sc_count,count(*) filter (where ledger='invocation' and estimate is null) as unpriced
      from dimensions group by bucket
    )
  , bucket_costs as (
      select bucket,currency,count(*) as priced,sum(estimate) as amount
      from dimensions where estimate is not null group by bucket,currency
    )
  , total_costs as (
      select currency,count(*) as priced,sum(estimate) as amount from dimensions where estimate is not null group by currency
    )
  , ranked_groups as (
      select g.*,row_number() over (partition by g.currency order by g.amount desc,g.label,g.group_id,g.basis) as rank_no,
        round(g.amount*100/nullif(t.amount,0),2) as share_percent
      from group_costs g join total_costs t on t.currency=g.currency
    )
  , budget_rows as (
      select bud.*,coalesce(a.name,'All consumers') as scope_label,
        i.inv_count,i.unpriced,i.same_currency,i.other_currency,i.amount_used,
        s.sc_count
      from ais_admin_monthly_budget bud cross join bounds b
        left join account a on a.uid=bud.consumer_fk
        cross join lateral (
          select count(*) as inv_count,count(*) filter (where v.estimate is null) as unpriced,
            count(*) filter (where v.estimate is not null and v.currency=bud.currency) as same_currency,
            count(*) filter (where v.estimate is not null and v.currency<>bud.currency) as other_currency,
            sum(v.estimate) filter (where v.currency=bud.currency) as amount_used
          from inv v where v.submitted>=b.month_lo and v.submitted<b.month_hi
            and (bud.consumer_fk is null or v.consumer_id=bud.consumer_fk)
        ) i
        cross join lateral (
          select count(*) as sc_count from sc v where v.submitted>=b.month_lo and v.submitted<b.month_hi
            and (bud.consumer_fk is null or v.consumer_id=bud.consumer_fk)
        ) s
      where bud.month_start=b.month_start
    )
  , ranked as (
      select i.*,row_number() over (partition by i.currency order by i.estimate desc,i.uid desc) as rank_no
      from inv i cross join bounds b where i.submitted>=b.start_at and i.estimate is not null
    )
  select
    jsonb_build_object(
      'period',case b.hours when 1 then '1h' when 24 then '24h' when 168 then '7d' else '30d' end,
      'dimension',b.dimension,'budgetMonth',to_char(b.month_start,'YYYY-MM-DD'),
      'windowStart',to_char(b.start_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'asOf',to_char(b.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'legacyTimeZone',b.legacy_tz,
      'invocations',(select count(*) from dimensions where ledger='invocation')::text,
      'structured',(select count(*) from dimensions where ledger='structured')::text,
      'unpriced',(select count(*) from dimensions where ledger='invocation' and estimate is null)::text,
      'costs',coalesce((select jsonb_agg(jsonb_build_object('currency',currency,'priced',priced::text,'amount',amount::text) order by currency) from total_costs),'[]'::jsonb),
      'allocations',coalesce((select jsonb_agg(jsonb_build_object(
        'groupId',g.group_id,'label',g.label,'basis',g.basis,'invocations',g.inv_count::text,'structured',g.sc_count::text,'unpriced',g.unpriced::text,
        'inputKnown',g.input_known::text,'inputTotal',g.input_total::text,'outputKnown',g.output_known::text,'outputTotal',g.output_total::text,
        'elapsedKnown',g.elapsed_known::text,'elapsedMeanMs',g.elapsed_avg::text,
        'costs',coalesce((select jsonb_agg(jsonb_build_object('currency',c.currency,'priced',c.priced::text,'amount',c.amount::text) order by c.currency)
          from group_costs c where c.group_id=g.group_id and c.label=g.label and c.basis=g.basis),'[]'::jsonb)
      ) order by g.inv_count desc,g.sc_count desc,g.label,g.group_id,g.basis) from allocation_groups g),'[]'::jsonb),
      'trend',coalesce((select jsonb_agg(jsonb_build_object(
        'bucketStart',to_char(g.bucket,'YYYY-MM-DD"T"HH24:MI:SS"Z"'),'invocations',g.inv_count::text,'structured',g.sc_count::text,'unpriced',g.unpriced::text,
        'costs',coalesce((select jsonb_agg(jsonb_build_object('currency',c.currency,'priced',c.priced::text,'amount',c.amount::text) order by c.currency)
          from bucket_costs c where c.bucket=g.bucket),'[]'::jsonb)
      ) order by g.bucket) from buckets g),'[]'::jsonb),
      'budgets',coalesce((select jsonb_agg(jsonb_build_object(
        'budgetId',r.uid::text,'scopeId',r.scope_key::text,'scopeLabel',r.scope_label,'currency',r.currency,'ceiling',r.amount::text,
        'warningPercent',r.warning_percent,'status',r.status,'note',r.note,'used',r.amount_used::text,
        'usedPercent',round(r.amount_used*100/r.amount,2)::text,
        'budgetState',case when r.status=2 then 'disabled' when r.amount_used is null then 'no_data'
          when r.amount_used>=r.amount then 'at_or_over' when r.amount_used*100>=r.amount*r.warning_percent then 'warning' else 'below_warning' end,
        'invocations',r.inv_count::text,'structured',r.sc_count::text,'unpriced',r.unpriced::text,
        'sameCurrency',r.same_currency::text,'otherCurrency',r.other_currency::text
      ) order by r.scope_key,r.currency) from budget_rows r),'[]'::jsonb),
      'consumers',coalesce((select jsonb_agg(jsonb_build_object('id',a.uid::text,'name',a.name,'status',a.status) order by a.name,a.uid) from account a),'[]'::jsonb),
      'leaders',coalesce((select jsonb_agg(jsonb_build_object('groupId',r.group_id,'label',r.label,'basis',r.basis,
        'currency',r.currency,'priced',r.priced::text,'amount',r.amount::text,'sharePercent',r.share_percent::text)
        order by r.currency,r.rank_no) from ranked_groups r where r.rank_no<=5),'[]'::jsonb),
      'samples',coalesce((select jsonb_agg(jsonb_build_object('entryKey','i:'||r.uid::text,'requestId',r.request_id,'label',r.consumer_name||' / '||r.provider_name,
        'currency',r.currency,'amount',r.estimate::text) order by r.currency,r.rank_no) from ranked r where r.rank_no<=5),'[]'::jsonb)
    )::text
  from bounds b
 |]

-- Match a unique ordinary invocation by its public UUID or qualified int4 key.
-- Ambiguous external IDs yield no row, not an arbitrary first result.
basisStmt :: Statement Text (Maybe Text)
basisStmt = [TH.maybeStatement|
  with matches as (
    select v.* from ais_admin_cost_observation v
    where 'i:'||v.uid::text=$1::text or v.request_id=$1::text
  )
  select
    jsonb_build_object('entryKey','i:'||v.uid::text,'requestId',v.request_id,'consumer',v.consumer_name,
      'provider',v.provider_name,'providerBasis',v.provider_basis,'model',v.model_name,'deployment',v.deployment_name,
      'capability',v.capability_name,'submitted',to_char(v.submitted at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'asOf',to_char(v.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'input',v.input_tokens::text,'cached',v.cached_input_tokens::text,'output',v.output_tokens::text,
      'rateDay',v.effective_day::text,'rateMode',v.mode,'currency',v.currency,'inputRate',v.input_rate::text,
      'cachedRate',v.cached_rate::text,'outputRate',v.output_rate::text,'source',v.source_note,
      'amount',v.estimate::text,'reason',v.cost_basis)::text
  from matches v where (select count(*) from matches)=1
 |]

-- Explicit setting of the single informational budget for the scope/month/
-- currency. Scope 0 denotes global; nonzero must resolve to an account.
-- Upsert is intentional for configuration, not a charge ledger or rate version.
saveBudgetStmt :: Statement (Text,Int32,Text,Text,Int32,Int32,Text) (Maybe Int64)
saveBudgetStmt = [TH.maybeStatement|
  insert into ais_admin_monthly_budget
    (month_start,consumer_fk,currency,amount,warning_percent,status,note)
  select
    ($1::text)::date,nullif($2::int4,0),$3::text,($4::text)::numeric,$5::int4,$6::int4,$7::text
  where $2::int4=0 or exists (select 1 from account a where a.uid=$2::int4)
  on conflict (month_start,scope_key,currency) do update
    set amount=excluded.amount,warning_percent=excluded.warning_percent,status=excluded.status,
      note=excluded.note,updated_at=clock_timestamp()
  returning uid::int8
 |]
