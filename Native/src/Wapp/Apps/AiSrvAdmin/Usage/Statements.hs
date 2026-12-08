{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Usage.Statements where
import Data.Int (Int32,Int64)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- Submission cohort, one statement snapshot. Costs are token-only estimates.
-- Price lookup uses historical deployment/function/provider IDs, never a
-- current function mapping or a mutable grant's present configuration.
consumptionStmt :: Statement Int32 Text
consumptionStmt = [TH.singletonStatement|
  with
    clock as (
      select statement_timestamp() as as_of, current_setting('TimeZone') as legacy_tz, $1::int4 as hours
    )
  , bounds as (
      select as_of,legacy_tz,hours,as_of-hours*interval '1 hour' as start_at from clock
    )
  , inv as (
      select
        q.uid, q.created_at at time zone b.legacy_tz as submitted,
        coalesce(nullif(btrim(q.resource_snapshot->>'provider'),''),p.name,'Unattributed') as provider_name,
        case when nullif(btrim(q.resource_snapshot->>'provider'),'') is not null then 'snapshot'
             when p.uid is not null then 'current_function' else 'unknown' end as basis,
        u.request_fk as usage_id,u.input_tokens,u.cached_input_tokens,u.output_tokens,
        case when first_response.response_at >= (q.created_at at time zone b.legacy_tz)
          then extract(epoch from (first_response.response_at-(q.created_at at time zone b.legacy_tz)))*1000 end as elapsed_ms,
        q.resource_snapshot
      from crequest q cross join bounds b
        left join servfunction f on f.eid=q.function_eid
        left join aiservice p on p.uid=f.aiservice_fk
        left join providerusage u on u.request_fk=q.uid and u.created_at<b.as_of
        left join lateral (
          select min(r.created_at at time zone b.legacy_tz) as response_at
          from cresponse r where r.crequest_fk=q.uid and r.created_at at time zone b.legacy_tz<b.as_of
        ) first_response on true
      where q.created_at at time zone b.legacy_tz>=b.start_at and q.created_at at time zone b.legacy_tz<b.as_of
    )
  , sc as (
      select
        s.request_id,
        coalesce(nullif(btrim(s.resource_snapshot->>'provider'),''),'Unattributed') as provider_name,
        case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then 'snapshot' else 'unknown' end as basis,
        case when s.state='completed' and s.completed_at>=s.created_at and s.completed_at<b.as_of
          then extract(epoch from (s.completed_at-s.created_at))*1000 end as elapsed_ms
      from sc_structured_request s cross join bounds b
      where s.created_at>=b.start_at and s.created_at<b.as_of
    )
  , rated as (
      select i.*, r.currency,
        case when r.mode='token' and i.input_tokens is not null and i.output_tokens is not null
          and (i.cached_input_tokens is not null or i.input_tokens=0 or r.input_rate=r.cached_rate)
          then ((i.input_tokens::numeric-coalesce(i.cached_input_tokens,0))*r.input_rate
             + coalesce(i.cached_input_tokens,0)::numeric*r.cached_rate+i.output_tokens::numeric*r.output_rate)*0.000001
        end as estimate
      from inv i
        left join lateral (
          select x.currency,x.mode,x.input_rate,x.cached_rate,x.output_rate
          from deploymentcap c
            join modeldeployment d on d.uid=c.deployment_fk
            join servfunction f on f.uid=c.function_fk
            join aiservice p on p.uid=c.aiservice_fk
            join ais_admin_token_rate x on x.capability_fk=c.uid
          where d.eid::text=i.resource_snapshot->>'deploymentId'
            and f.eid::text=i.resource_snapshot->>'functionId'
            and p.eid::text=i.resource_snapshot->>'providerId'
            and c.capability=i.resource_snapshot->>'capability'
            and x.effective_day<=(i.submitted at time zone 'UTC')::date
          order by x.effective_day desc limit 1
        ) r on true
    )
  , asset_refs as (
      select l.uid as link_uid,a.uid as asset_uid,a.size
      from inv i join cresponse r on r.crequest_fk=i.uid
        join assetresponselink l on l.response_fk=r.uid
        join asset a on a.uid=l.asset_fk cross join bounds b
      where r.created_at at time zone b.legacy_tz<b.as_of
        and l.created_at at time zone b.legacy_tz<b.as_of and a.created_at at time zone b.legacy_tz<b.as_of
    )
  , unique_assets as (select distinct asset_uid,size from asset_refs)
  , sums as (
      select count(*) as requests,count(usage_id) as usage_rows,
        count(input_tokens) as input_known,sum(input_tokens) as input_total,
        count(cached_input_tokens) as cached_known,sum(cached_input_tokens) as cached_total,
        count(output_tokens) as output_known,sum(output_tokens) as output_total,
        count(elapsed_ms) as elapsed_known,round(avg(elapsed_ms),2) as elapsed_avg,
        count(*) filter (where estimate is null) as unpriced
      from rated
    )
  , sc_sums as (select count(*) as requests,count(elapsed_ms) as elapsed_known,round(avg(elapsed_ms),2) as elapsed_avg from sc)
  , cost_rows as (
      select currency,count(*) as requests,sum(estimate) as amount from rated where estimate is not null group by currency
    )
  , provider_rows as (
      select provider_name,basis,count(*) as inv_count,0::bigint as sc_count,
        count(input_tokens) as input_known,sum(input_tokens) as input_total,
        count(output_tokens) as output_known,sum(output_tokens) as output_total
      from inv group by provider_name,basis
      union all
      select provider_name,basis,0::bigint,count(*),0::bigint,null::numeric,0::bigint,null::numeric
      from sc group by provider_name,basis
    )
  , provider_counts as (
      select provider_name,basis,sum(inv_count) as inv_count,sum(sc_count) as sc_count,
        sum(input_known) as input_known,sum(input_total) as input_total,
        sum(output_known) as output_known,sum(output_total) as output_total
      from provider_rows group by provider_name,basis
    )
  select jsonb_build_object(
    'period',case b.hours when 1 then '1h' when 24 then '24h' when 168 then '7d' else '30d' end,
    'windowStart',to_char(b.start_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'asOf',to_char(b.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'legacyTimeZone',b.legacy_tz,
    'invocationRequests',s.requests::text,'structuredRequests',scs.requests::text,'usageRows',s.usage_rows::text,
    'inputTokens',jsonb_build_object('known',s.input_known::text,'total',s.input_total::text),
    'cachedTokens',jsonb_build_object('known',s.cached_known::text,'total',s.cached_total::text),
    'outputTokens',jsonb_build_object('known',s.output_known::text,'total',s.output_total::text),
    'responseMs',jsonb_build_object('known',s.elapsed_known::text,'total',s.elapsed_avg::text),
    'structuredMs',jsonb_build_object('known',scs.elapsed_known::text,'total',scs.elapsed_avg::text),
    'assetCount',(select count(*) from unique_assets)::text,
    'assetBytes',(select coalesce(sum(size),0) from unique_assets)::text,
    'assetLinks',(select count(*) from asset_refs)::text,
    'unpricedRequests',s.unpriced::text,
    'costs',coalesce((select jsonb_agg(jsonb_build_object('costCurrency',currency,'pricedRequests',requests::text,'estimatedCost',amount::text) order by currency) from cost_rows),'[]'::jsonb),
    'providers',coalesce((select jsonb_agg(jsonb_build_object('providerName',provider_name,'basis',basis,'invRequests',inv_count::text,'scRequests',sc_count::text,
      'providerInput',jsonb_build_object('known',input_known::text,'total',input_total::text),
      'providerOutput',jsonb_build_object('known',output_known::text,'total',output_total::text)) order by provider_name,basis) from provider_counts),'[]'::jsonb)
  )::text
  from bounds b cross join sums s cross join sc_sums scs
 |]

pricingStmt :: Statement Int64 (Maybe Text)
pricingStmt = [TH.maybeStatement|
  select jsonb_build_object(
    'capabilityId',c.uid::text,
    'contextLabel',p.name||' / '||d.wire_model||' / '||c.capability||' / '||f.label,
    'todayUtc',to_char(statement_timestamp() at time zone 'UTC','YYYY-MM-DD'),
    'versions',coalesce((
      select jsonb_agg(jsonb_build_object(
        'effectiveDay',to_char(r.effective_day,'YYYY-MM-DD'),'mode',r.mode,'currency',r.currency,
        'inputRate',r.input_rate::text,'cachedRate',r.cached_rate::text,'outputRate',r.output_rate::text,'sourceNote',r.source_note
      ) order by r.effective_day desc)
      from ais_admin_token_rate r where r.capability_fk=c.uid
    ),'[]'::jsonb)
  )::text
  from deploymentcap c
    join modeldeployment d on d.uid=c.deployment_fk
    join servfunction f on f.uid=c.function_fk
    join aiservice p on p.uid=c.aiservice_fk
  where c.uid=$1::int8
 |]

-- Explicit append only, including unpriced intervals; no implicit overwrite.
appendRateStmt :: Statement (Int64,Text,Text,Text,Text,Text,Text,Text) (Maybe Int64)
appendRateStmt = [TH.maybeStatement|
  insert into ais_admin_token_rate
    (capability_fk,effective_day,mode,currency,input_rate,cached_rate,output_rate,source_note)
  select
    c.uid,($2::text)::date,$3::text,$4::text,($5::text)::numeric,($6::text)::numeric,($7::text)::numeric,$8::text
  from deploymentcap c
  where c.uid=$1::int8
  on conflict (capability_fk,effective_day) do nothing
  returning capability_fk::int8
 |]
