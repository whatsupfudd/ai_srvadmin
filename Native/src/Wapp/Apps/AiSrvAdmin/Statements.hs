{-# LANGUAGE QuasiQuotes #-}
module Wapp.Apps.AiSrvAdmin.Statements where
import Data.Text (Text)
import Data.Int (Int32)
import Data.UUID (UUID)
import Data.Vector (Vector)
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH
import Wapp.Apps.AiSrvAdmin.Types

type DbRow = (Text,Text,Text,Int32,Text)
listStmt :: Catalogue -> Statement () (Vector DbRow)
listStmt Providers = [TH.vectorStatement|
  select p.eid::text,p.name::text,p.description::text,p.status::int4,
  ((select count(*) from servaccount a where a.service_fk=p.uid)::text || ' accounts · ' ||
  (select count(*) from modeldeployment d where d.aiservice_fk=p.uid)::text || ' deployments')::text as note
  from aiservice p order by lower(p.name),p.uid
  |]
listStmt Accounts = [TH.vectorStatement|
  select a.uid::text,a.acctname::text,p.name::text,a.status::int4,
  ((select count(*) from servauth s where s.servaccount_fk=a.uid and s.status=1)::text || ' active credentials')::text
  from servaccount a join aiservice p on p.uid=a.service_fk order by p.name,a.acctname,a.uid
  |]
listStmt Functions = [TH.vectorStatement|
  select f.eid::text,f.label::text,p.name::text,f.status::int4,f.endpoint::text
  from servfunction f join aiservice p on p.uid=f.aiservice_fk order by p.name,f.label,f.uid
  |]
listStmt Models = [TH.vectorStatement|
  select m.eid::text,m.name::text,m.developer::text,m.status::int4,m.revision::text
  from aimodel m order by m.developer,m.name,m.revision,m.uid
  |]
listStmt Deployments = [TH.vectorStatement|
  select d.eid::text,d.wire_model::text,(p.name || ' / ' || m.name)::text,d.status::int4,
  (d.protocol || case when d.region='' then '' else ' / ' || d.region end)::text
  from modeldeployment d join aiservice p on p.uid=d.aiservice_fk join aimodel m on m.uid=d.model_fk
  order by p.name,d.wire_model,d.uid
  |]
listStmt Capabilities = [TH.vectorStatement|
  select c.uid::text,c.capability::text,(d.wire_model || ' / ' || f.label)::text,c.status::int4,c.constraints::text
  from deploymentcap c join modeldeployment d on d.uid=c.deployment_fk join servfunction f on f.uid=c.function_fk
  order by d.wire_model,c.capability,c.uid
  |]
listStmt Consumers = [TH.vectorStatement|
  select a.eid::text,a.name::text,'AI Server account'::text,a.status::int4,
  ((select count(*) from resourcegrant g where g.account_fk=a.uid)::text || ' configured grants')::text
  from account a order by a.name,a.uid
  |]
listStmt Grants = [TH.vectorStatement|
  select g.eid::text,a.name::text,(p.name || ' / ' || d.wire_model || ' / ' || c.capability)::text,g.status::int4,
  (case when exists(select 1 from ais_resource_description e where e.grant_uid=g.uid) then 'Catalogue eligible' else 'Not catalogue eligible' end
   || ' · ' || pa.acctname || ' · output cap: ' || coalesce(g.max_output_tokens::text,'none'))::text
  from resourcegrant g join account a on a.uid=g.account_fk join deploymentcap c on c.uid=g.capability_fk
  join modeldeployment d on d.uid=c.deployment_fk join aiservice p on p.uid=g.aiservice_fk
  join servaccount pa on pa.uid=g.provider_account_fk order by a.name,p.name,d.wire_model,g.uid
  |]

-- Provider names are dispatch keys: updates never rename an existing service.
-- Creation is explicit; duplicate names produce Nothing, not silent upsert.
createProviderStmt :: Statement (Text, Text, Int32) (Maybe DbRow)
createProviderStmt = [TH.maybeStatement|
  insert into aiservice (name,description,status) values ($1::text,$2::text,$3::int4)
  on conflict do nothing
  returning eid::text,name::text,description::text,status::int4,'New provider'::text
  |]
updateProviderStmt :: Statement (UUID,Text,Text,Int32) (Maybe DbRow)
updateProviderStmt = [TH.maybeStatement|
  update aiservice set description=$3::text,status=$4::int4
  where eid=$1::uuid and name=$2::text
  returning eid::text,name::text,description::text,status::int4,'Updated provider'::text
  |]
