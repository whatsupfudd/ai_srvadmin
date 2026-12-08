{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Admin.Statements where
import Data.Int (Int32)
import Data.Text (Text)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH

-- The secret column never appears in a returned projection. Only a boolean
-- records whether the stored value is nonblank; this is not a live key check.
editorStmt :: Statement (Text,Int32) (Maybe Text)
editorStmt = [TH.maybeStatement|
 with options as (select $1::text as kind,$2::int4 as ident), entries as (
   select o.kind,''::text as ident,p.uid,p.name as provider_name,p.status as provider_status,''::text as entity_name,
    2::int4 as status,case when o.kind='newAccount' then 1 else 0 end as auth_method,
    ''::text as endpoint,'provider-metered'::text as pricing,'explicit-resource-grant'::text as privilege,'[]'::text as categories,'[]'::jsonb as creds
   from options o join aiservice p on p.uid=o.ident where o.kind in ('newAccount','newFunction') and p.status<>3
   union all
   select o.kind,a.uid::text,p.uid,p.name,p.status,a.acctname,a.status,a.authmethod,''::text,''::text,''::text,'[]'::text,
    coalesce((select jsonb_agg(jsonb_build_object('credentialLabel',k.idlabel,'credentialStatus',k.status,
      'credentialCreated',k.created_at::text,'credentialNonEmpty',btrim(k.secret)<>'') order by k.created_at desc,k.idlabel,k.status)
      from servauth k where k.servaccount_fk=a.uid),'[]'::jsonb)
   from options o join servaccount a on a.uid=o.ident join aiservice p on p.uid=a.service_fk where o.kind='account'
   union all
   select o.kind,f.uid::text,p.uid,p.name,p.status,f.label,f.status,0::int4,f.endpoint,f.pricingrule,f.privilegerule,to_jsonb(f.category)::text,'[]'::jsonb
   from options o join servfunction f on f.uid=o.ident join aiservice p on p.uid=f.aiservice_fk where o.kind='function'
 ) select jsonb_build_object('editorKind',kind,'entityId',ident,'providerId',uid::text,'providerName',provider_name,'providerStatus',provider_status,
   'entityName',entity_name,'entityStatus',status,'authMethod',auth_method,'endpoint',endpoint,'pricingRule',pricing,
   'privilegeRule',privilege,'categories',categories,'credentials',creds)::text from entries
 |]

-- Each statement is executed inside a transaction after taking the same table
-- lock used by the AI Server's provisioning scripts. No implicit upsert.
createAccountStmt :: Statement (Int32,Text,Int32) (Maybe Int32)
createAccountStmt = [TH.maybeStatement|
 insert into servaccount (service_fk,acctname,authmethod,status)
 select p.uid,$2::text,1,$3::int4 from aiservice p where p.uid=$1::int4 and p.status<>3
 and not exists(select 1 from servaccount a where a.service_fk=p.uid and a.acctname=$2::text)
 returning uid::int4
 |]
updateAccountStmt :: Statement (Int32,Int32,Text,Int32) (Maybe Int32)
updateAccountStmt = [TH.maybeStatement|
 update servaccount a set acctname=$3::text,status=$4::int4
 where a.service_fk=$1::int4 and a.uid=$2::int4
 and not exists(select 1 from servaccount x where x.service_fk=a.service_fk and x.acctname=$3::text and x.uid<>a.uid)
 returning a.uid::int4
 |]

createFunctionStmt :: Statement (Int32,Text,Int32,Text,Text,Text,Text) (Maybe Int32)
createFunctionStmt = [TH.maybeStatement|
 insert into servfunction (aiservice_fk,label,status,endpoint,pricingrule,privilegerule,category)
 select p.uid,$2::text,$3::int4,$4::text,$5::text,$6::text,
   array(select jsonb_array_elements_text(($7::text)::jsonb))::text[]
 from aiservice p where p.uid=$1::int4 and p.status<>3
 and not exists(select 1 from servfunction f where f.aiservice_fk=p.uid and f.label=$2::text)
 returning uid::int4
 |]
updateFunctionStmt :: Statement (Int32,Int32,Text,Int32,Text,Text,Text,Text) (Maybe Int32)
updateFunctionStmt = [TH.maybeStatement|
 update servfunction f set status=$4::int4,endpoint=$5::text,pricingrule=$6::text,privilegerule=$7::text,
   category=array(select jsonb_array_elements_text(($8::text)::jsonb))::text[]
 where f.aiservice_fk=$1::int4 and f.uid=$2::int4 and f.label=$3::text
 returning f.uid::int4
 |]

-- servauth has no primary key: act on the account's active set, not on an
-- ambiguous individual row. For install require zero active rows; for rotate
-- require at least one (including repair of an ambiguous active set). The CTE
-- dependency makes insertion conditional on the appropriate active-set update.
-- Disable retains historical rows and works for retired or legacy accounts.
credentialStmt :: Statement (Int32,Int32,Text,Text,Text) (Maybe Int32)
credentialStmt = [TH.maybeStatement|
 with opts as (select $1::int4 as pid,$2::int4 as aid,$3::text as op,$4::text as label,$5::text as secret),
 target as (
   select a.uid,o.op,o.label,o.secret,(select count(*) from servauth k where k.servaccount_fk=a.uid and k.status=1) as active_count
   from opts o join servaccount a on a.uid=o.aid and a.service_fk=o.pid join aiservice p on p.uid=a.service_fk
   where o.op='disableCredentials' or (a.authmethod=1 and a.status<>3 and p.status<>3)
 ), revoked as (
   update servauth k set status=2 from target t
   where k.servaccount_fk=t.uid and k.status=1 and t.op in ('rotateCredential','disableCredentials') returning k.servaccount_fk
 ), installed as (
   insert into servauth (servaccount_fk,status,idlabel,secret)
   select t.uid,1,t.label,t.secret from target t
   where (t.op='installCredential' and t.active_count=0)
      or (t.op='rotateCredential' and t.active_count>0 and (select count(*) from revoked)=t.active_count)
   returning servaccount_fk
 ) select servaccount_fk::int4 from installed
 union all select t.uid::int4 from target t where t.op='disableCredentials' and (select count(*) from revoked)=t.active_count
 |]
