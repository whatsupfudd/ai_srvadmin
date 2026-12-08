{-# LANGUAGE QuasiQuotes #-}
{-# LANGUAGE OverloadedStrings #-}
module Wapp.Apps.AiSrvAdmin.Provision.Read (getTree, treeStmt) where
import qualified Data.Aeson as A
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import qualified Hasql.Pool as P
import qualified Hasql.Session as S
import Hasql.Statement (Statement)
import qualified Hasql.TH as TH
import Wapp.Apps.AiSrvAdmin.Provision.Types
import Wapp.Apps.AiSrvAdmin.Types (Failure(..))

treeStmt :: Statement () T.Text
treeStmt = [TH.singletonStatement|
 with nodes(k,parent,kind,label,detail,status,ref) as (
 select 'providers'::text,''::text,'group'::text,'Providers'::text,''::text,null::int,''::text
 union all select 'models','','group','Model identities','Shared by deployments',null,''
 union all select 'consumers','','group','Consumers','Access grants by consumer',null,''
 union all select 'p:'||p.uid,'providers','provider',p.name,p.description,p.status,p.eid::text from aiservice p
 union all select 'pa:'||p.uid,'p:'||p.uid,'group','Provider accounts','',null,'' from aiservice p
 union all select 'pf:'||p.uid,'p:'||p.uid,'group','Service functions','',null,'' from aiservice p
 union all select 'pd:'||p.uid,'p:'||p.uid,'group','Model deployments','',null,'' from aiservice p
 union all select 'a:'||a.uid,'pa:'||a.service_fk,'account',a.acctname,
  (select count(*) from servauth s where s.servaccount_fk=a.uid and s.status=1)::text||' active credential records',a.status,a.uid::text from servaccount a
 union all select 'f:'||f.uid,'pf:'||f.aiservice_fk,'function',f.label,f.endpoint,f.status,f.eid::text from servfunction f
 union all select 'd:'||d.uid,'pd:'||d.aiservice_fk,'deployment',d.wire_model,
  m.developer||' / '||m.name||' / '||m.revision||' · '||d.protocol||case when d.region='' then '' else ' / '||d.region end,d.status,d.eid::text
  from modeldeployment d join aimodel m on m.uid=d.model_fk
 union all select 'cap:'||c.uid,'d:'||c.deployment_fk,'capability',c.capability,f.label||' · '||c.constraints::text,c.status,c.uid::text
  from deploymentcap c join servfunction f on f.uid=c.function_fk
 union all select 'm:'||m.uid,'models','model',m.name,m.developer||' / '||m.revision,m.status,m.eid::text from aimodel m
 union all select 'u:'||a.uid,'consumers','consumer',a.name,'AI Server account',a.status,a.eid::text from account a
 union all select 'g:'||g.uid,'u:'||g.account_fk,'grant',p.name||' / '||d.wire_model||' / '||c.capability,
  pa.acctname||' · '||case when exists(select 1 from ais_resource_description x where x.grant_uid=g.uid) then 'Catalogue eligible' else 'Not catalogue eligible' end||' · output cap: '||coalesce(g.max_output_tokens::text,'none'),g.status,g.eid::text
  from resourcegrant g join deploymentcap c on c.uid=g.capability_fk join modeldeployment d on d.uid=c.deployment_fk
  join aiservice p on p.uid=g.aiservice_fk join servaccount pa on pa.uid=g.provider_account_fk
 ) select jsonb_build_object('nodes',coalesce(jsonb_agg(jsonb_build_object('nodeKey',k,'parentKey',parent,'nodeKind',kind,
 'nodeLabel',label,'nodeDetail',detail,'nodeStatus',status,'refId',ref) order by lower(label),k),'[]'::jsonb))::text from nodes
 |]

getTree :: P.Pool -> IO (Either Failure Tree)
getTree pool = do
  r <- P.use pool (S.statement () treeStmt)
  pure $ case r of
    Left e -> Left (Failure "database_error" (T.pack (show e)))
    Right t -> either (Left . Failure "invalid_projection" . T.pack) Right (A.eitherDecodeStrict' (TE.encodeUtf8 t))
