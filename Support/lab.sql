\set ON_ERROR_STOP on
-- Apply once to dedicated AI Server development DB AFTER EXP-01. No external calls.
BEGIN;
INSERT INTO aiservice(name,description,status) VALUES ('ais-adm-lab','AiSrvAdminLab fixture — no provider adapter',1) RETURNING uid AS pid \gset
INSERT INTO servaccount(service_fk,acctname,authmethod,status) VALUES (:pid,'lab-account',1,1) RETURNING uid AS paid \gset
INSERT INTO servauth(servaccount_fk,status,idlabel,secret) VALUES (:paid,1,'lab-key','synthetic-not-a-provider-key');
INSERT INTO servfunction(aiservice_fk,label,pricingrule,privilegerule,endpoint,category,status)
VALUES (:pid,'message','unpriced','explicit-resource-grant','https://example.invalid/lab',ARRAY['text-generation'],1) RETURNING uid AS fid,eid AS feid \gset
INSERT INTO aimodel(developer,name,revision) VALUES ('AiSrvAdminLab','LabText','r1') RETURNING uid AS mid \gset
INSERT INTO modeldeployment(aiservice_fk,model_fk,wire_model,protocol,region) VALUES (:pid,:mid,'labtext-r1','lab.fixture','sandbox') RETURNING uid AS did \gset
INSERT INTO deploymentcap(deployment_fk,aiservice_fk,function_fk,capability,constraints) VALUES (:did,:pid,:fid,'text-generation','{}') RETURNING uid AS cid \gset
INSERT INTO account(name) VALUES ('ais-adm-lab-consumer') RETURNING uid AS aid \gset
INSERT INTO authentication(account_fk,method,secret,status) VALUES (:aid,2,encode(sha256(convert_to('synthetic-not-a-service-token','UTF8')),'hex'),1);
INSERT INTO resourcegrant(account_fk,capability_fk,aiservice_fk,provider_account_fk,max_output_tokens) VALUES (:aid,:cid,:pid,:paid,1000) RETURNING uid AS gid \gset
INSERT INTO crequest(account_fk,function_eid,params,created_at,resource_grant_fk,resource_snapshot)
SELECT :aid,:'feid'::uuid,'{}'::jsonb, timestamp '2026-12-06 10:00:00', :gid, description FROM ais_resource_description WHERE grant_uid=:gid RETURNING uid AS rid \gset
INSERT INTO reqexec(crequest_fk,created_at,kind) VALUES (:rid,timestamp '2026-12-06 10:00:00',1),(:rid,timestamp '2026-12-06 10:00:02',2);
INSERT INTO cresponse(crequest_fk,created_at,kind,content) VALUES (:rid,timestamp '2026-12-06 10:00:02',1,'Synthetic lab response');
INSERT INTO providerusage(request_fk,provider_request_id,input_tokens,output_tokens,cached_input_tokens,raw_usage) VALUES (:rid,'lab-request',100,20,0,'{"input_tokens":100,"output_tokens":20}');
COMMIT;
-- No assets or pricing for this fixture. Catalogue eligibility is true, adapter execution is not supported.
