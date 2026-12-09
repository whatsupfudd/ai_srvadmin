{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Asset.Statements where
import Data.Int (Int32)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- Inventory is row-based, not an S3 bucket census. Filter before pagination.
listStmt :: Statement Text Text
listStmt = [TH.singletonStatement|
  with
    opts as (select ($1::text)::jsonb as q, statement_timestamp() as observed, current_setting('TimeZone') as tz)
  , classified as (
      select a.*,
        case when nullif(btrim(a.contenttype),'') is null then 'unknown'
          when lower(a.contenttype) like 'image/%' then 'image'
          when lower(a.contenttype) like 'audio/%' then 'audio'
          when lower(a.contenttype) like 'video/%' then 'video'
          when lower(a.contenttype) like 'text/%' or lower(a.contenttype) in ('application/pdf','application/json') then 'document'
          else 'other' end as media,
        (select count(*) from assetresponselink l where l.asset_fk=a.uid) as links,
        (select count(*) from assetresponselink l where l.asset_fk=a.uid and l.status=1) as active_links,
        (select count(*) from asset x where x.eid=a.eid) as eid_rows
      from asset a
    )
  , filtered as (
      select a.* from classified a cross join opts o
      where (o.q->>'status'='all' or a.status::text=o.q->>'status' or (o.q->>'status'='other' and a.status not in (1,2,3)))
        and (o.q->>'media'='all' or a.media=o.q->>'media')
        and (o.q->>'association'='all' or (o.q->>'association'='linked' and a.links>0)
          or (o.q->>'association'='unlinked' and a.links=0) or (o.q->>'association'='no_active' and a.active_links=0))
        and (o.q->>'search'='' or
          (left(o.q->>'search',3)='id:' and o.q->>'search'='id:'||a.uid::text) or
          (left(o.q->>'search',3)<>'id:' and (
            strpos(lower(a.eid::text||' '||coalesce(a.name,'')||' '||coalesce(a.contenttype,'')),lower(o.q->>'search'))>0
            or exists (select 1 from assetresponselink l join cresponse r on r.uid=l.response_fk
              join crequest q on q.uid=r.crequest_fk join account u on u.uid=q.account_fk
              where l.asset_fk=a.uid and strpos(lower(q.eid::text||' '||r.eid::text||' '||u.name),lower(o.q->>'search'))>0))))
    )
  , candidates as (
      select f.* from filtered f cross join opts o
      where (o.q->>'before')::int4=0 or f.uid<(o.q->>'before')::int4
      order by f.uid desc limit 21
    )
  , page as (select * from candidates order by uid desc limit 20)
  select jsonb_build_object(
    'query',o.q,'observedAt',to_char(o.observed at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'timeZone',o.tz,
    'recordCount',(select count(*) from filtered)::text,
    'distinctKeys',(select count(distinct eid) from filtered)::text,
    'knownSizeRows',(select count(*) from filtered where size>=0)::text,
    'metadataBytes',(select sum(size) from filtered where size>=0)::text,
    'unlinkedRows',(select count(*) from filtered where links=0)::text,
    'nextBefore',case when (select count(*) from candidates)>20 then (select min(uid)::text from page) else null end,
    'rows',coalesce((select jsonb_agg(jsonb_build_object(
      'assetUid',a.uid::text,'assetId',a.eid::text,'createdAt',a.created_at::text,'assetStatus',a.status,
      'assetName',left(a.name,240),'mediaType',a.contenttype,'sizeBytes',a.size::text,'assetVersion',a.version,
      'linkCount',a.links::text,'activeLinks',a.active_links::text,'eidRows',a.eid_rows::text
    ) order by a.uid desc) from page a),'[]'::jsonb)
  )::text from opts o
 |]

-- Lineage pagination is independent of inventory pagination. Retain disabled
-- and retired associations, and keep response/request identities distinct.
detailStmt :: Statement (Int32,Int32) (Maybe Text)
detailStmt = [TH.maybeStatement|
  with
    candidates as (
      select l.* from assetresponselink l
      where l.asset_fk=$1::int4 and ($2::int4=0 or l.uid<$2::int4)
      order by l.uid desc limit 51
    )
  , page as (select * from candidates order by uid desc limit 50)
  select jsonb_build_object(
    'asset',jsonb_build_object(
      'assetUid',a.uid::text,'assetId',a.eid::text,'createdAt',a.created_at::text,'assetStatus',a.status,
      'assetName',left(a.name,240),'mediaType',a.contenttype,'sizeBytes',a.size::text,'assetVersion',a.version,
      'linkCount',(select count(*) from assetresponselink l where l.asset_fk=a.uid)::text,
      'activeLinks',(select count(*) from assetresponselink l where l.asset_fk=a.uid and l.status=1)::text,
      'eidRows',(select count(*) from asset x where x.eid=a.eid)::text
    ),
    'description',left(a.description,4000),'notes',left(a.notes,4000),
    'editableMetadata',coalesce(length(a.name),0)<=240 and coalesce(length(a.description),0)<=4000 and coalesce(length(a.notes),0)<=4000,
    'lineage',coalesce((select jsonb_agg(jsonb_build_object(
      'linkUid',l.uid::text,'linkStatus',l.status,'linkedAt',l.created_at::text,'responseId',r.eid::text,
      'requestUid',q.uid::text,'requestId',q.eid::text,'consumerName',u.name,
      'providerLabel',coalesce(nullif(q.resource_snapshot->>'provider',''),'Unattributed (no snapshot)')
    ) order by l.uid desc)
    from page l join cresponse r on r.uid=l.response_fk join crequest q on q.uid=r.crequest_fk join account u on u.uid=q.account_fk),'[]'::jsonb),
    'nextLink',case when (select count(*) from candidates)>50 then (select min(uid)::text from page) else null end,
    'observedDetailAt',to_char(statement_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'detailTimeZone',current_setting('TimeZone')
  )::text from asset a where a.uid=$1::int4
 |]

-- No physical deletes, version increments or changes to immutable object keys.
-- Refuse editing an oversized legacy field, preventing silent truncation.
saveMetadataStmt :: Statement (Int32,Text,Text,Text) (Maybe Int32)
saveMetadataStmt = [TH.maybeStatement|
  update asset
    set name=nullif($2::text,''),description=nullif($3::text,''),notes=nullif($4::text,'')
  where uid=$1::int4 and coalesce(length(name),0)<=240 and coalesce(length(description),0)<=4000 and coalesce(length(notes),0)<=4000
  returning uid::int4
 |]

setStatusStmt :: Statement (Int32,Int32) (Maybe Int32)
setStatusStmt = [TH.maybeStatement|
  update asset
    set status=$2::int4
  where uid=$1::int4 and $2::int4 in (1,2,3)
  returning uid::int4
 |]

setLinkStmt :: Statement (Int32,Int32,Int32) (Maybe Int32)
setLinkStmt = [TH.maybeStatement|
  update assetresponselink
    set status=$3::int4
  where asset_fk=$1::int4 and uid=$2::int4 and $3::int4 in (1,2,3)
  returning asset_fk::int4
 |]
