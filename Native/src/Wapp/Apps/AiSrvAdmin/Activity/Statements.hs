{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Activity.Statements (activityStmt, detailStmt) where
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

activityStmt :: Statement Text Text
activityStmt = [TH.singletonStatement|
  with bounds as (select ($1::text)::jsonb as q, statement_timestamp() as as_of, current_setting('TimeZone') as legacy_tz),
 inv as (
 select 'i:'||q.uid::text as entry_key,q.eid::text as request_id,'invocation'::text as ledger_kind,
 q.created_at at time zone b.legacy_tz as submitted,
 case when exists(select 1 from cresponse r where r.crequest_fk=q.uid and r.created_at at time zone b.legacy_tz<b.as_of) then 'response'
      when terminal.kind=5 then 'error' when terminal.kind=4 then 'timeout' else 'unresolved' end as outcome,
 coalesce(nullif(btrim(q.resource_snapshot->>'provider'),''),p.name,'Unattributed') as provider_name,
 case when nullif(btrim(q.resource_snapshot->>'provider'),'') is not null then 'snapshot' when p.uid is not null then 'current_function' else 'unknown' end as basis,
 a.name::text as consumer_name,coalesce(nullif(q.resource_snapshot->>'wireModel',''),'Unknown') as model_name,
 coalesce(nullif(q.resource_snapshot->>'functionLabel',''),f.label,'Unknown') as operation_name,
 q.uid as inv_uid, null::uuid as sc_id
 from crequest q cross join bounds b join account a on a.uid=q.account_fk
 left join servfunction f on f.eid=q.function_eid left join aiservice p on p.uid=f.aiservice_fk
 left join lateral (select e.kind from reqexec e where e.crequest_fk=q.uid and e.kind in (4,5)
 and e.created_at at time zone b.legacy_tz<b.as_of order by e.created_at desc,e.uid desc limit 1) terminal on true
 where q.created_at at time zone b.legacy_tz<b.as_of and b.q->>'ledger' in ('all','invocation') and (b.q->>'period'='all' or q.created_at at time zone b.legacy_tz >= b.as_of - (case b.q->>'period' when '1h' then 1 when '24h' then 24 when '7d' then 168 else 720 end)*interval '1 hour')
 ), sc as (
 select 's:'||s.request_id::text as entry_key,s.request_id::text as request_id,'structured'::text as ledger_kind,
 s.created_at as submitted,case when s.state='running' and s.deadline<=b.as_of then 'overdue' else s.state end as outcome,
 coalesce(nullif(btrim(s.resource_snapshot->>'provider'),''),'Unattributed') as provider_name,
 case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then 'snapshot' else 'unknown' end as basis,
 a.name::text as consumer_name,coalesce(nullif(s.resource_snapshot->>'wireModel',''),'Unknown') as model_name,
 coalesce(nullif(s.resource_snapshot->>'functionLabel',''),'Structured request') as operation_name,
 null::int as inv_uid,s.request_id as sc_id
 from sc_structured_request s cross join bounds b join account a on a.uid=s.account_fk
 where s.created_at<b.as_of and b.q->>'ledger' in ('all','structured') and (b.q->>'period'='all' or s.created_at >= b.as_of - (case b.q->>'period' when '1h' then 1 when '24h' then 24 when '7d' then 168 else 720 end)*interval '1 hour')
 ), records as (select * from inv union all select * from sc), filtered as (
 select r.* from records r cross join bounds b
 where (b.q->>'outcome'='all' or r.outcome=b.q->>'outcome')
 and (b.q->>'search'='' or r.entry_key=b.q->>'search' or (left(b.q->>'search',2) not in ('i:','s:') and strpos(lower(concat_ws(' ',r.request_id,r.provider_name,r.consumer_name,r.model_name,r.operation_name)),lower(b.q->>'search'))>0))
 and (b.q->>'cursorTime'='' or (r.submitted,r.entry_key)<(nullif(b.q->>'cursorTime','')::timestamptz,b.q->>'cursorKey'))
 order by r.submitted desc,r.entry_key desc limit 21
 ), page as (select * from filtered order by submitted desc,entry_key desc limit 20)
 select jsonb_build_object('query',b.q,'asOf',to_char(b.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'legacyTimeZone',b.legacy_tz,
 'entries',coalesce((select jsonb_agg(jsonb_build_object('entryKey',r.entry_key,'requestId',r.request_id,'ledgerKind',r.ledger_kind,
 'submitted',to_char(r.submitted at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'outcomeName',r.outcome,'providerName',r.provider_name,
 'attribution',r.basis,'consumerName',r.consumer_name,'modelName',r.model_name,'operationName',r.operation_name) order by r.submitted desc,r.entry_key desc) from page r),'[]'::jsonb),
 'hasMore',(select count(*)>20 from filtered))::text from bounds b
  |]

detailStmt :: Statement Text (Maybe Text)
detailStmt = [TH.maybeStatement|
  with bounds as (select $1::text as wanted, statement_timestamp() as as_of, current_setting('TimeZone') as legacy_tz),
 inv as (
 select 'i:'||q.uid::text as entry_key,q.eid::text as request_id,'invocation'::text as ledger_kind,
 q.created_at at time zone b.legacy_tz as submitted,
 case when exists(select 1 from cresponse r where r.crequest_fk=q.uid and r.created_at at time zone b.legacy_tz<b.as_of) then 'response'
      when terminal.kind=5 then 'error' when terminal.kind=4 then 'timeout' else 'unresolved' end as outcome,
 coalesce(nullif(btrim(q.resource_snapshot->>'provider'),''),p.name,'Unattributed') as provider_name,
 case when nullif(btrim(q.resource_snapshot->>'provider'),'') is not null then 'snapshot' when p.uid is not null then 'current_function' else 'unknown' end as basis,
 a.name::text as consumer_name,coalesce(nullif(q.resource_snapshot->>'wireModel',''),'Unknown') as model_name,
 coalesce(nullif(q.resource_snapshot->>'functionLabel',''),f.label,'Unknown') as operation_name,
 q.uid as inv_uid, null::uuid as sc_id
 from crequest q cross join bounds b join account a on a.uid=q.account_fk
 left join servfunction f on f.eid=q.function_eid left join aiservice p on p.uid=f.aiservice_fk
 left join lateral (select e.kind from reqexec e where e.crequest_fk=q.uid and e.kind in (4,5)
 and e.created_at at time zone b.legacy_tz<b.as_of order by e.created_at desc,e.uid desc limit 1) terminal on true
 where q.created_at at time zone b.legacy_tz<b.as_of and 'i:'||q.uid::text=b.wanted
 ), sc as (
 select 's:'||s.request_id::text as entry_key,s.request_id::text as request_id,'structured'::text as ledger_kind,
 s.created_at as submitted,case when s.state='running' and s.deadline<=b.as_of then 'overdue' else s.state end as outcome,
 coalesce(nullif(btrim(s.resource_snapshot->>'provider'),''),'Unattributed') as provider_name,
 case when nullif(btrim(s.resource_snapshot->>'provider'),'') is not null then 'snapshot' else 'unknown' end as basis,
 a.name::text as consumer_name,coalesce(nullif(s.resource_snapshot->>'wireModel',''),'Unknown') as model_name,
 coalesce(nullif(s.resource_snapshot->>'functionLabel',''),'Structured request') as operation_name,
 null::int as inv_uid,s.request_id as sc_id
 from sc_structured_request s cross join bounds b join account a on a.uid=s.account_fk
 where s.created_at<b.as_of and 's:'||s.request_id::text=b.wanted
 ), records as (select * from inv union all select * from sc)
 select jsonb_build_object('entry',jsonb_build_object('entryKey',r.entry_key,'requestId',r.request_id,'ledgerKind',r.ledger_kind,
 'submitted',to_char(r.submitted at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'outcomeName',r.outcome,'providerName',r.provider_name,
 'attribution',r.basis,'consumerName',r.consumer_name,'modelName',r.model_name,'operationName',r.operation_name),'observedAt',to_char(b.as_of at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'timeZone',b.legacy_tz,
 'requestPreview',jsonb_build_object('previewText',case when false then null else left(coalesce(q.params::text,s.request_body::text),8000) end,'originalChars',length(coalesce(q.params::text,s.request_body::text))::text,'omitted',(false and coalesce(q.params::text,s.request_body::text) is not null),'truncated',(not (false) and coalesce(length(coalesce(q.params::text,s.request_body::text))>8000,false))),
 'snapshotPreview',jsonb_build_object('previewText',case when false then null else left(coalesce(q.resource_snapshot::text,s.resource_snapshot::text),8000) end,'originalChars',length(coalesce(q.resource_snapshot::text,s.resource_snapshot::text))::text,'omitted',(false and coalesce(q.resource_snapshot::text,s.resource_snapshot::text) is not null),'truncated',(not (false) and coalesce(length(coalesce(q.resource_snapshot::text,s.resource_snapshot::text))>8000,false))),
 'grantRef',coalesce(q.resource_grant_fk,s.resource_grant_fk)::text,
 'elapsedMs',case when coalesce(first_response.response_at,s.completed_at)>=r.submitted then round(extract(epoch from (coalesce(first_response.response_at,s.completed_at)-r.submitted))*1000)::text else null end,
 'deadline',to_char(s.deadline at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'settledAt',to_char(s.completed_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'failureCode',s.failure_code,
 'structuredResult',jsonb_build_object('previewText',case when false then null else left(s.result::text,8000) end,'originalChars',length(s.result::text)::text,'omitted',(false and s.result::text is not null),'truncated',(not (false) and coalesce(length(s.result::text)>8000,false))),
 'events',coalesce((select jsonb_agg(jsonb_build_object('eventTime',to_char(e.created_at at time zone b.legacy_tz at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'eventKind',e.kind,
 'eventNote',left(e.notes,2000),'noteTruncated',coalesce(length(e.notes)>2000,false)) order by e.created_at,e.uid) from
 (select * from reqexec e where e.crequest_fk=q.uid and e.created_at at time zone b.legacy_tz<b.as_of order by e.created_at,e.uid limit 50) e),'[]'::jsonb),
 'eventCount',(select count(*) from reqexec e where e.crequest_fk=q.uid and e.created_at at time zone b.legacy_tz<b.as_of)::text,
 'responses',coalesce((select jsonb_agg(jsonb_build_object('responseId',x.eid::text,'responseTime',to_char(x.created_at at time zone b.legacy_tz at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'responseKind',x.kind,
 'responsePreview',jsonb_build_object('previewText',case when x.kind=3 then null else left(x.content,4000) end,'originalChars',length(x.content)::text,'omitted',(x.kind=3 and x.content is not null),'truncated',(not (x.kind=3) and coalesce(length(x.content)>4000,false)))) order by x.created_at,x.uid) from
 (select * from cresponse x where x.crequest_fk=q.uid and x.created_at at time zone b.legacy_tz<b.as_of order by x.created_at,x.uid limit 20) x),'[]'::jsonb),
 'responseCount',(select count(*) from cresponse x where x.crequest_fk=q.uid and x.created_at at time zone b.legacy_tz<b.as_of)::text,
 'assetLinks',coalesce((select jsonb_agg(jsonb_build_object('assetUid',a.uid::text,'assetId',a.eid::text,'assetName',left(a.name,240),'mediaType',a.contenttype,'sizeBytes',a.size::text,
 'assetStatus',a.status,'linkStatus',z.status,'linkedResponseId',z.response_id) order by z.link_uid) from
 (select l.uid as link_uid,l.asset_fk,l.status,x.eid::text as response_id from assetresponselink l join cresponse x on x.uid=l.response_fk
 where x.crequest_fk=q.uid and x.created_at at time zone b.legacy_tz<b.as_of and l.created_at at time zone b.legacy_tz<b.as_of order by l.uid limit 50) z join asset a on a.uid=z.asset_fk),'[]'::jsonb),
 'assetLinkCount',(select count(*) from assetresponselink l join cresponse x on x.uid=l.response_fk where x.crequest_fk=q.uid and x.created_at at time zone b.legacy_tz<b.as_of and l.created_at at time zone b.legacy_tz<b.as_of)::text,
 'usage',case when u.uid is null then null else jsonb_build_object('inputTokens',u.input_tokens::text,'outputTokens',u.output_tokens::text,'cachedInputTokens',u.cached_input_tokens::text,'providerRequestId',left(u.provider_request_id,500)) end
 )::text from records r cross join bounds b
 left join crequest q on q.uid=r.inv_uid left join sc_structured_request s on s.request_id=r.sc_id
 left join providerusage u on u.request_fk=q.uid and u.created_at<b.as_of
 left join lateral (select min(x.created_at at time zone b.legacy_tz) as response_at from cresponse x where x.crequest_fk=q.uid and x.created_at at time zone b.legacy_tz<b.as_of) first_response on true

  |]
