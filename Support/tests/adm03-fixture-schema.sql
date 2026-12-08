-- Session-local shadows of columns used by ADM03. No persistent writes.
set local timezone='UTC';
create temp table account(uid int primary key,eid uuid,name text,status int);
create temp table aiservice(uid int primary key,eid uuid,name text,description text,status int);
create temp table servfunction(uid int primary key,eid uuid unique,aiservice_fk int,label text,endpoint text,status int);
create temp table servaccount(uid int primary key,service_fk int,acctname text,status int);
create temp table servauth(servaccount_fk int,status int,secret text);
create temp table aimodel(uid bigint primary key,eid uuid,developer text,name text,revision text,status int);
create temp table modeldeployment(uid bigint primary key,eid uuid,aiservice_fk int,model_fk bigint,wire_model text,protocol text,region text,status int);
create temp table deploymentcap(uid bigint primary key,deployment_fk bigint,aiservice_fk int,function_fk int,capability text,constraints jsonb,status int);
create temp table resourcegrant(uid bigint primary key,eid uuid,account_fk int,capability_fk bigint,aiservice_fk int,provider_account_fk int,max_output_tokens int,status int);
create temp table ais_resource_description(grant_uid bigint);
create temp table crequest(uid int primary key,eid uuid,account_fk int,function_eid uuid,params jsonb,created_at timestamp,resource_grant_fk bigint,resource_snapshot jsonb);
create temp table reqexec(uid int primary key,crequest_fk int,created_at timestamp,kind int,notes text);
create temp table cresponse(uid int primary key,eid uuid,crequest_fk int,created_at timestamp,kind int,content text);
create temp table sc_structured_request(account_fk int,request_id uuid primary key,request_body jsonb,state text,deadline timestamptz,result jsonb,failure_code text,created_at timestamptz,completed_at timestamptz,resource_grant_fk bigint,resource_snapshot jsonb);
create temp table providerusage(uid bigint primary key,request_fk int unique,provider_request_id text,input_tokens bigint,output_tokens bigint,cached_input_tokens bigint,created_at timestamptz);
create temp table asset(uid int primary key,eid uuid,name text,contenttype text,size bigint,status int);
create temp table assetresponselink(uid int primary key,asset_fk int,response_fk int,created_at timestamp,status int);
