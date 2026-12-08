{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Resource.Statements where
import Data.Int (Int32,Int64)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- Every branch returns the same shape. Choices are scoped to the parent.
editorStmt :: Statement (Text,Int64) (Maybe Text)
editorStmt = [TH.maybeStatement|
  with
    o as (select $1::text as kind,$2::int8 as ident)
  , targets (kind,entity,parent,context,status,developer,model_name,revision,wire,protocol,region,capability,config,selected) as (
      select
        o.kind,0::bigint,0::bigint,'Shared model identities'::text,2,''::text,''::text,''::text,''::text,''::text,''::text,''::text,'{}'::text,''::text
      from o
      where o.kind='newModel' and o.ident=0
      union all
        select
          o.kind,m.uid,0,'Shared model identities',m.status,m.developer,m.name,m.revision,'','','','','{}',''
        from o join aimodel m on m.uid=o.ident
        where o.kind='model'
      union all
        select
          o.kind,0,p.uid,p.name,2,'','','','','','','','{}',''
        from o join aiservice p on p.uid=o.ident
        where o.kind='newDeployment' and p.status<>3
      union all
        select
          o.kind,d.uid,p.uid,p.name,d.status,m.developer,m.name,m.revision,d.wire_model,d.protocol,d.region,'','{}',m.developer||' / '||m.name||' / '||m.revision
        from o join modeldeployment d on d.uid=o.ident
          join aiservice p on p.uid=d.aiservice_fk
          join aimodel m on m.uid=d.model_fk
        where o.kind='deployment'
      union all
        select
          o.kind,0,d.uid,p.name||' / '||d.wire_model,2,'','','','','','','','{}',''
        from o join modeldeployment d on d.uid=o.ident
          join aiservice p on p.uid=d.aiservice_fk
          join aimodel m on m.uid=d.model_fk
        where o.kind='newCapability' and d.status<>3 and p.status<>3 and m.status<>3
      union all
        select
          o.kind,c.uid,d.uid,p.name||' / '||d.wire_model,c.status,'','','','','','',c.capability,c.constraints::text,f.label
        from o join deploymentcap c on c.uid=o.ident
          join modeldeployment d on d.uid=c.deployment_fk
          join aiservice p on p.uid=d.aiservice_fk
          join servfunction f on f.uid=c.function_fk
        where o.kind='capability'
    )
  , related as (
      select
        c.uid,c.deployment_fk
      from targets t join modeldeployment d on
          (t.kind='model' and d.model_fk=t.entity) or (t.kind='deployment' and d.uid=t.entity) or (t.kind='capability' and d.uid=t.parent)
        join deploymentcap c on c.deployment_fk=d.uid
      where t.kind<>'capability' or c.uid=t.entity
  )
  select
    jsonb_build_object(
      'editorKind',t.kind, 'entityId'
      , case when t.entity=0 then '' else t.entity::text end
      ,'parentId', t.parent::text, 'contextLabel', t.context, 'entityStatus', t.status
      , 'developer', t.developer, 'modelName' , t.model_name, 'revision', t.revision, 'wireModel', t.wire, 'protocol'
      , t.protocol, 'region', t.region, 'capability', t.capability, 'constraints', t.config, 'selectedLabel', t.selected, 'choices'
      , case
        when t.kind='newDeployment' then
          coalesce((
            select
              jsonb_agg(jsonb_build_object('choiceId', m.uid::text, 'choiceLabel', m.developer||' / '||m.name||' / '||m.revision, 'choiceStatus', m.status)
                order by m.developer, m.name, m.revision, m.uid
              )
            from aimodel m where m.status<>3
          )
          , '[]'::jsonb)
        when t.kind='newCapability' then
          coalesce((
            select
              jsonb_agg(jsonb_build_object('choiceId', f.uid::text, 'choiceLabel', f.label, 'choiceStatus', f.status)
                order by f.label, f.uid
              )
            from servfunction f join modeldeployment d on d.aiservice_fk=f.aiservice_fk
            where d.uid=t.parent and f.status<>3 and not exists (select 1 from deploymentcap c where c.deployment_fk=d.uid and c.function_fk=f.uid))
            , '[]'::jsonb
          )
        else '[]'::jsonb
        end
      , 'relatedDeployments'
      , (select count(*)
          from modeldeployment d
          where (t.kind='model' and d.model_fk=t.entity) or (t.kind='deployment' and d.uid=t.entity) or (t.kind='capability' and d.uid=t.parent)
        )::text
      , 'relatedCapabilities'
      , (select count(*) from related)::text
      , 'relatedGrants'
      , (select count(*) from resourcegrant g join related r on r.uid=g.capability_fk)::text
      , 'eligibleGrants'
      , (select count(*)
          from resourcegrant g join related r on r.uid=g.capability_fk
          where exists (select 1 from ais_resource_description a where a.grant_uid=g.uid)
        )::text
    )::text
  from targets t
 |]


createModelStmt :: Statement (Text,Text,Text,Int32) (Maybe Int64)
createModelStmt = [TH.maybeStatement|
  insert into aimodel
    (developer,name,revision,status)
  values
    ($1::text,$2::text,$3::text,$4::int4)
  on conflict (developer,name,revision) do nothing
  returning uid::int8
 |]


setModelStatusStmt :: Statement (Int64,Int32) (Maybe Int64)
setModelStatusStmt = [TH.maybeStatement|
  update aimodel
    set status=$2::int4
  where uid=$1::int8
  returning uid::int8
 |]


createDeploymentStmt :: Statement (Int64,Int64,Text,Text,Text,Int32) (Maybe Int64)
createDeploymentStmt = [TH.maybeStatement|
  insert into modeldeployment
    (aiservice_fk,model_fk,wire_model,protocol,region,status)
    select p.uid,m.uid,$3::text,$4::text,$5::text,$6::int4 from aiservice p cross join aimodel m
    where p.uid=$1::int8 and m.uid=$2::int8 and p.status<>3 and m.status<>3
  on conflict (aiservice_fk,wire_model,protocol,region) do nothing
  returning uid::int8
 |]


setDeploymentStatusStmt :: Statement (Int64,Int64,Int32) (Maybe Int64)
setDeploymentStatusStmt = [TH.maybeStatement|
  update modeldeployment
    set status=$3::int4
  where aiservice_fk=$1::int8 and uid=$2::int8
  returning uid::int8
 |]


createCapabilityStmt :: Statement (Int64,Int64,Text,Text,Int32) (Maybe Int64)
createCapabilityStmt = [TH.maybeStatement|
  insert into deploymentcap (deployment_fk,aiservice_fk,function_fk,capability,constraints,status)
  select d.uid,d.aiservice_fk,f.uid,$3::text,($4::text)::jsonb,$5::int4
  from modeldeployment d join aiservice p on p.uid=d.aiservice_fk join aimodel m on m.uid=d.model_fk
  join servfunction f on f.aiservice_fk=d.aiservice_fk
  where d.uid=$1::int8 and f.uid=$2::int8 and d.status<>3 and p.status<>3 and m.status<>3 and f.status<>3
  on conflict (deployment_fk,function_fk) do nothing returning uid::int8
 |]


updateCapabilityStmt :: Statement (Int64,Int64,Text,Int32) (Maybe Int64)
updateCapabilityStmt = [TH.maybeStatement|
  update deploymentcap set constraints=($3::text)::jsonb,status=$4::int4 where deployment_fk=$1::int8 and uid=$2::int8 returning uid::int8
 |]
