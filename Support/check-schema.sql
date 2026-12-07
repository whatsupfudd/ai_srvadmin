\set ON_ERROR_STOP on
-- Read-only preflight on EXP-01 schema; fails early if expected objects are missing.
SELECT eid,name,status FROM aiservice LIMIT 0;
SELECT service_fk,acctname,status FROM servaccount LIMIT 0;
SELECT servaccount_fk,status FROM servauth LIMIT 0;
SELECT eid,label,aiservice_fk,endpoint,status FROM servfunction LIMIT 0;
SELECT eid,developer,name,revision,status FROM aimodel LIMIT 0;
SELECT eid,aiservice_fk,model_fk,wire_model,protocol,region,status FROM modeldeployment LIMIT 0;
SELECT uid,deployment_fk,function_fk,capability,constraints,status FROM deploymentcap LIMIT 0;
SELECT eid,name,status FROM account LIMIT 0;
SELECT eid,account_fk,capability_fk,provider_account_fk,max_output_tokens,status FROM resourcegrant LIMIT 0;
SELECT grant_uid,description FROM ais_resource_description LIMIT 0;
