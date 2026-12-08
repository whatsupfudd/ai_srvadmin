{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Consumer.Statements where
import Data.Int (Int32, Int64)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- The projection intentionally excludes authentication.secret and cconnection.token.
editorStmt :: Statement (Text,Int64) (Maybe Text)
editorStmt = [TH.maybeStatement|
  with
    o as (select $1::text as kind,$2::int8 as ident)
  , targets (kind,entity,consumer,consumer_name,status,consumer_status,resource_label,output_limit,eligible) as (
      select o.kind,0::bigint,0::int4,''::text,2::int4,2::int4,''::text,''::text,false
      from o
      where o.kind='newConsumer' and o.ident=0
      union all
        select o.kind,a.uid::bigint,a.uid,a.name,a.status,a.status,'','',false
        from o join account a on a.uid=o.ident
        where o.kind='consumer'
      union all
        select o.kind,0,a.uid,a.name,2,a.status,'','',false
        from o join account a on a.uid=o.ident
        where o.kind='newGrant' and a.status<>3
      union all
        select o.kind,g.uid,a.uid,a.name,g.status,a.status,
          p.name||' / '||d.wire_model||' / '||c.capability||' / '||pa.acctname||' · '||d.protocol||' / '||d.region||' · '||f.label,
          coalesce(g.max_output_tokens::text,''),
          exists (select 1 from ais_resource_description x where x.grant_uid=g.uid)
        from o join resourcegrant g on g.uid=o.ident
          join account a on a.uid=g.account_fk
          join deploymentcap c on c.uid=g.capability_fk
          join modeldeployment d on d.uid=c.deployment_fk
          join servfunction f on f.uid=c.function_fk
          join aiservice p on p.uid=g.aiservice_fk
          join servaccount pa on pa.uid=g.provider_account_fk
        where o.kind='grant'
    )
  , pairs as (
      select c.uid as cap_id,pa.uid as account_id,
        p.name||' / '||d.wire_model||' / '||c.capability||' / '||pa.acctname||' · '||d.protocol||' / '||d.region||' · '||f.label as label,
        (t.consumer_status=1 and p.status=1 and d.status=1 and m.status=1 and c.status=1 and f.status=1 and pa.status=1
          and exists (select 1 from authentication au where au.account_fk=t.consumer and au.status=1 and au.method in (1,2))
          and (select count(*) from servauth k where k.servaccount_fk=pa.uid and k.status=1)=1
          and exists (select 1 from servauth k where k.servaccount_fk=pa.uid and k.status=1 and btrim(k.secret)<>'')
        ) as ready
      from targets t cross join deploymentcap c
        join modeldeployment d on d.uid=c.deployment_fk and d.aiservice_fk=c.aiservice_fk
        join aimodel m on m.uid=d.model_fk
        join servfunction f on f.uid=c.function_fk and f.aiservice_fk=c.aiservice_fk
        join aiservice p on p.uid=c.aiservice_fk
        join servaccount pa on pa.service_fk=p.uid
      where t.kind='newGrant' and t.consumer_status<>3 and p.status<>3 and d.status<>3 and m.status<>3
        and c.status<>3 and f.status<>3 and pa.status<>3 and pa.authmethod=1
        and not exists (select 1 from resourcegrant g where g.account_fk=t.consumer and g.capability_fk=c.uid and g.provider_account_fk=pa.uid)
    )
  select
    jsonb_build_object(
      'editorKind',t.kind,'entityId',case when t.entity=0 then '' else t.entity::text end
      , 'consumerId',t.consumer::text,'consumerName',t.consumer_name,'entityStatus',t.status,'consumerStatus',t.consumer_status
      , 'resourceLabel',t.resource_label,'outputLimit',t.output_limit,'eligible',t.eligible
      , 'authRecords',coalesce((
          select jsonb_agg(jsonb_build_object('authId',au.uid::text,'authMethod',au.method,'authStatus',au.status,'authCreated',au.created_at::text)
            order by au.created_at desc,au.uid desc)
          from authentication au where au.account_fk=t.consumer and t.kind='consumer'
        ),'[]'::jsonb)
      , 'choices',coalesce((
          select jsonb_agg(jsonb_build_object('choiceId',cap_id::text||':'||account_id::text,'choiceLabel',label,'choiceReady',ready)
            order by ready desc,label,cap_id,account_id)
          from pairs
        ),'[]'::jsonb)
      , 'configuredGrants',(select count(*) from resourcegrant g where g.account_fk=t.consumer)::text
      , 'eligibleGrants',(select count(*) from ais_resource_description x where x.account_fk=t.consumer)::text
      , 'uncancelledSessions',(select count(*) from cconnection cc where cc.account_fk=t.consumer
          and not exists (select 1 from ccancel x where x.connection_fk=cc.uid))::text
    )::text
  from targets t
 |]

createConsumerStmt :: Statement (Text,Int32) (Maybe Int32)
createConsumerStmt = [TH.maybeStatement|
  insert into account (name,status)
  values ($1::text,$2::int4)
  on conflict (name) do nothing
  returning uid::int4
 |]

-- A suspension or retirement revokes all active methods and cancels every
-- recorded uncancelled session, as in ais01_revoke_user.sql. Enabling never revives them.
setConsumerStatusStmt :: Statement (Int32,Int32) (Maybe Int32)
setConsumerStatusStmt = [TH.maybeStatement|
  with
    changed as (
      update account set status=$2::int4
      where uid=$1::int4
      returning uid,status
    )
  , revoked as (
      update authentication au set status=2
      from changed a
      where au.account_fk=a.uid and au.status=1 and a.status<>1
      returning au.uid
    )
  , cancelled as (
      insert into ccancel (connection_fk,reason)
      select cc.uid,'account suspended or retired'
      from changed a join cconnection cc on cc.account_fk=a.uid
      where a.status<>1 and not exists (select 1 from ccancel x where x.connection_fk=cc.uid)
      returning connection_fk
    )
  select uid::int4 from changed
 |]

-- Match existing AI Server token format and method-2 SHA256 verifier.
-- All former active authentication methods are revoked on rotation.
-- No plaintext is persisted. A failed precondition produces no side effects.
tokenStmt :: Statement (Int32,Text) (Maybe Text)
tokenStmt = [TH.maybeStatement|
  with
    o as (select $1::int4 as aid,$2::text as op)
  , target as (
      select a.uid,o.op
      from o join account a on a.uid=o.aid
      where (o.op in ('revokeTokens','cancelSessions'))
        or (a.status<>3 and o.op='issueToken' and not exists (select 1 from authentication au where au.account_fk=a.uid and au.status=1))
        or (a.status<>3 and o.op='rotateToken' and exists (select 1 from authentication au where au.account_fk=a.uid and au.status=1))
    )
  , token as materialized (
      select t.uid,'ais_'||replace(uuid_generate_v4()::text,'-','')||replace(uuid_generate_v4()::text,'-','') as value
      from target t where t.op in ('issueToken','rotateToken')
    )
  , revoked as (
      update authentication au set status=2
      from target t
      where au.account_fk=t.uid and au.status=1 and t.op in ('rotateToken','revokeTokens')
      returning au.uid
    )
  , installed as (
      insert into authentication (account_fk,method,secret,status)
      select t.uid,2,encode(sha256(convert_to(t.value,'UTF8')),'hex'),1
      from token t
      returning account_fk
    )
  , cancelled as (
      insert into ccancel (connection_fk,reason)
      select cc.uid,'consumer authentication or session administration'
      from target t join cconnection cc on cc.account_fk=t.uid
      where t.op in ('issueToken','rotateToken','revokeTokens','cancelSessions')
        and not exists (select 1 from ccancel x where x.connection_fk=cc.uid)
      returning connection_fk
    )
  select
    jsonb_build_object('committedKind','consumer','committedId',t.uid::text,
      'committedMessage',case t.op when 'issueToken' then 'Service token issued; previously recorded sessions cancelled.' when 'rotateToken' then 'Active credentials replaced and recorded sessions cancelled.'
        when 'revokeTokens' then 'Active credentials revoked and recorded sessions cancelled.' else 'Recorded sessions cancelled.' end,
      'oneTimeToken',tok.value)::text
  from target t left join token tok on tok.uid=t.uid
    left join installed i on i.account_fk=t.uid
  where t.op in ('revokeTokens','cancelSessions') or i.account_fk is not null
 |]

-- Disabled parents can be staged, retired parents cannot gain new grants.
-- A grant's local status is independent of effective eligibility.
createGrantStmt :: Statement (Int32,Int64,Int32,Int32,Maybe Int32) (Maybe Int64)
createGrantStmt = [TH.maybeStatement|
  insert into resourcegrant (account_fk,capability_fk,aiservice_fk,provider_account_fk,status,max_output_tokens)
  select a.uid,c.uid,c.aiservice_fk,pa.uid,$4::int4,$5::int4?
  from account a cross join deploymentcap c
    join modeldeployment d on d.uid=c.deployment_fk and d.aiservice_fk=c.aiservice_fk
    join aimodel m on m.uid=d.model_fk
    join servfunction f on f.uid=c.function_fk and f.aiservice_fk=c.aiservice_fk
    join aiservice p on p.uid=c.aiservice_fk
    join servaccount pa on pa.service_fk=p.uid
  where a.uid=$1::int4 and c.uid=$2::int8 and pa.uid=$3::int4 and pa.authmethod=1
    and a.status<>3 and c.status<>3 and d.status<>3 and m.status<>3 and f.status<>3 and p.status<>3 and pa.status<>3
  on conflict (account_fk,capability_fk,provider_account_fk) do nothing
  returning uid::int8
 |]

updateGrantStmt :: Statement (Int32,Int64,Int32,Maybe Int32) (Maybe Int64)
updateGrantStmt = [TH.maybeStatement|
  update resourcegrant
    set status=$3::int4,max_output_tokens=$4::int4?
  where account_fk=$1::int4 and uid=$2::int8
  returning uid::int8
 |]
