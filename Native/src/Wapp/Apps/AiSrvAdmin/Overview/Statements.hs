{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Overview.Statements (overviewStmt) where
import Data.Int (Int32)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- The final text cast makes the SQL/JSON projection explicit. Decode into the
-- typed Overview in Read; never return unvalidated DB JSON to Fuddle.
-- $1 is the validated rolling-window duration in hours.
overviewStmt :: Statement Int32 Text
overviewStmt = [TH.singletonStatement|
  with options as (
    select $1::int4 as hours, statement_timestamp() as as_of,
      current_setting('TimeZone') as legacy_tz
  ), bounds as (
    select hours, as_of, legacy_tz,
      as_of - hours * interval '1 hour' as start_at,
      case hours when 1 then 12 when 24 then 24 when 168 then 7 else 30 end as slots
    from options
  ), legacy as (
    select q.uid, q.created_at at time zone b.legacy_tz as submitted,
      case
        when exists (select 1 from cresponse r where r.crequest_fk=q.uid
            and r.created_at at time zone b.legacy_tz < b.as_of) then 'response'
        when terminal.kind=5 then 'error'
        when terminal.kind=4 then 'timeout'
        else 'unresolved'
      end as outcome,
      case when nullif(btrim(q.resource_snapshot->>'provider'),'') is not null
           then btrim(q.resource_snapshot->>'provider')
           when p.uid is not null then p.name
           else 'Unattributed' end as provider_name,
      case when nullif(btrim(q.resource_snapshot->>'provider'),'') is not null then 'snapshot'
           when p.uid is not null then 'current_function'
           else 'unknown' end as basis
    from crequest q cross join bounds b
    left join servfunction f on f.eid=q.function_eid
    left join aiservice p on p.uid=f.aiservice_fk
    left join lateral (
      select e.kind from reqexec e where e.crequest_fk=q.uid and e.kind in (4,5)
        and e.created_at at time zone b.legacy_tz < b.as_of
      order by e.created_at desc,e.uid desc limit 1
    ) terminal on true
    where q.created_at at time zone b.legacy_tz < b.as_of
  ), sc as (
    select s.created_at as submitted,
      case when s.state='running' and s.deadline<=b.as_of then 'overdue' else s.state end as outcome,
      coalesce(nullif(btrim(s.resource_snapshot->>'provider'),''),'Unattributed') as provider_name,
      case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then 'snapshot' else 'unknown' end as basis
    from sc_structured_request s cross join bounds b where s.created_at<b.as_of
  ), inv_window as (
    select l.* from legacy l cross join bounds b where l.submitted>=b.start_at
  ), sc_window as (
    select s.* from sc s cross join bounds b where s.submitted>=b.start_at
  ), inv_stats as (
    select count(*) as total, count(*) filter(where outcome='response') as responses,
      count(*) filter(where outcome='error') as errors,
      count(*) filter(where outcome='timeout') as timeouts,
      count(*) filter(where outcome='unresolved') as unresolved
    from inv_window
  ), sc_stats as (
    select count(*) as total, count(*) filter(where outcome='completed') as completed,
      count(*) filter(where outcome='failed') as failed,
      count(*) filter(where outcome='running') as running,
      count(*) filter(where outcome='unknown') as unknowns,
      count(*) filter(where outcome='overdue') as overdue
    from sc_window
  ), slot_bounds as (
    select i, b.start_at + (b.hours * 3600.0 / b.slots) * interval '1 second' * i as lo,
      b.start_at + (b.hours * 3600.0 / b.slots) * interval '1 second' * (i+1) as hi
    from bounds b cross join lateral generate_series(0,b.slots-1) as g(i)
  ), slot_counts as (
    select sb.i, sb.lo, sb.hi,
      (select count(*) from inv_window l where l.submitted>=sb.lo and l.submitted<sb.hi) as inv_count,
      (select count(*) from sc_window s where s.submitted>=sb.lo and s.submitted<sb.hi) as sc_count
    from slot_bounds sb
  ), provider_rows as (
    select provider_name,basis,count(*) as inv_count,0::bigint as sc_count from inv_window group by provider_name,basis
    union all
    select provider_name,basis,0::bigint as inv_count,count(*) as sc_count from sc_window group by provider_name,basis
  ), provider_counts as (
    select provider_name,basis,sum(inv_count) as inv_count,sum(sc_count) as sc_count
    from provider_rows group by provider_name,basis
  )
  select jsonb_build_object(
    'period',case b.hours when 1 then '1h' when 24 then '24h' when 168 then '7d' else '30d' end,
    'windowStart',to_char(b.start_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'asOf',to_char(b.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'legacyTimeZone',b.legacy_tz,
    'invocations',jsonb_build_object('invTotal',i.total::text,'invResponses',i.responses::text,
      'invErrors',i.errors::text,'invTimeouts',i.timeouts::text,'invUnresolved',i.unresolved::text,
      'invSuccessPct',round(100.0*i.responses/nullif(i.responses+i.errors+i.timeouts,0),1)::text),
    'structured',jsonb_build_object('scTotal',s.total::text,'scCompleted',s.completed::text,'scFailed',s.failed::text,
      'scRunning',s.running::text,'scUnknown',s.unknowns::text,'scOverdue',s.overdue::text,
      'scSuccessPct',round(100.0*s.completed/nullif(s.completed+s.failed,0),1)::text),
    'inventory',jsonb_build_object(
      'providersEnabled',(select count(*) from aiservice where status=1)::text,
      'modelsEnabled',(select count(*) from aimodel where status=1)::text,
      'deploymentsEnabled',(select count(*) from modeldeployment where status=1)::text,
      'consumersEnabled',(select count(*) from account where status=1)::text,
      'grantsEnabled',(select count(*) from resourcegrant where status=1)::text,
      'grantsEligible',(select count(*) from ais_resource_description)::text,
      'grantsIneligible',(select count(*) from resourcegrant g where g.status=1 and not exists
        (select 1 from ais_resource_description d where d.grant_uid=g.uid))::text,
      'accountsCredentialIssues',(select count(*) from servaccount a where a.status=1 and
        (a.authmethod<>1 or (select count(*) from servauth k where k.servaccount_fk=a.uid and k.status=1)<>1
         or not exists(select 1 from servauth k where k.servaccount_fk=a.uid and k.status=1 and btrim(k.secret)<>'')))::text),
    'outstanding',jsonb_build_object(
      'invOutstanding',(select count(*) from legacy where outcome='unresolved')::text,
      'scRecordedRunning',(select count(*) from sc where outcome='running')::text,
      'scDeadlinePassed',(select count(*) from sc where outcome='overdue')::text),
    'buckets',coalesce((select jsonb_agg(jsonb_build_object(
      'bucketStart',to_char(lo at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'bucketEnd',to_char(hi at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'bucketInvocations',inv_count::text,'bucketStructured',sc_count::text) order by i) from slot_counts),'[]'::jsonb),
    'providers',coalesce((select jsonb_agg(jsonb_build_object('provider',provider_name,'basis',basis,
      'providerInvocations',inv_count::text,'providerStructured',sc_count::text)
      order by provider_name,basis) from provider_counts),'[]'::jsonb)
  )::text as payload
  from bounds b cross join inv_stats i cross join sc_stats s
  |]
