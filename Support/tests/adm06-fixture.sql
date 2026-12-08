-- Temporary stand-ins for AI Server schema; no persistent DDL or provider calls.
-- Requires the existing uuid-ossp extension used by AI Server.
create temp table account (uid serial primary key, name text not null unique, status int not null check (status in (1,2,3)));
create temp table authentication (uid serial primary key, account_fk int not null references account(uid), method int not null, secret text not null, status int not null, created_at timestamp not null default now());
create temp table cconnection (uid serial primary key, account_fk int not null references account(uid), token text not null);
create temp table ccancel (connection_fk int not null references cconnection(uid), reason text not null);
create temp table aiservice (uid int primary key, name text not null, status int not null);
create temp table aimodel (uid bigint primary key, status int not null);
create temp table modeldeployment (uid bigint primary key, aiservice_fk int not null references aiservice(uid), model_fk bigint not null references aimodel(uid), wire_model text not null, protocol text not null, region text not null, status int not null, unique (uid,aiservice_fk));
create temp table servfunction (uid int primary key, aiservice_fk int not null references aiservice(uid), label text not null, status int not null, unique (uid,aiservice_fk));
create temp table deploymentcap (uid bigint primary key, deployment_fk bigint not null, aiservice_fk int not null, function_fk int not null, capability text not null, status int not null, foreign key (deployment_fk,aiservice_fk) references modeldeployment(uid,aiservice_fk), foreign key (function_fk,aiservice_fk) references servfunction(uid,aiservice_fk), unique (uid,aiservice_fk));
create temp table servaccount (uid int primary key, service_fk int not null references aiservice(uid), acctname text not null, authmethod int not null, status int not null, unique (uid,service_fk));
create temp table servauth (servaccount_fk int not null references servaccount(uid), secret text not null, status int not null);
create temp table resourcegrant (uid bigint generated always as identity (start with 9007199254740993) primary key, account_fk int not null references account(uid), capability_fk bigint not null, aiservice_fk int not null, provider_account_fk int not null, status int not null check (status in (1,2,3)), max_output_tokens int check (max_output_tokens>0), foreign key (capability_fk,aiservice_fk) references deploymentcap(uid,aiservice_fk), foreign key (provider_account_fk,aiservice_fk) references servaccount(uid,service_fk), unique (account_fk,capability_fk,provider_account_fk));
-- Reproduce all eligibility predicates of EXP-01; omit unused projection fields.
create temp view ais_resource_description as
select g.uid as grant_uid,g.account_fk
from resourcegrant g join account a on a.uid=g.account_fk
 join deploymentcap c on c.uid=g.capability_fk and c.aiservice_fk=g.aiservice_fk
 join modeldeployment d on d.uid=c.deployment_fk and d.aiservice_fk=c.aiservice_fk
 join aimodel m on m.uid=d.model_fk
 join servfunction f on f.uid=c.function_fk and f.aiservice_fk=c.aiservice_fk
 join aiservice p on p.uid=g.aiservice_fk
 join servaccount pa on pa.uid=g.provider_account_fk and pa.service_fk=p.uid
where g.status=1 and a.status=1 and c.status=1 and d.status=1 and m.status=1 and f.status=1 and p.status=1 and pa.status=1 and pa.authmethod=1
 and exists (select 1 from authentication au where au.account_fk=a.uid and au.status=1 and au.method in (1,2))
 and (select count(*) from servauth k where k.servaccount_fk=pa.uid and k.status=1)=1
 and exists (select 1 from servauth k where k.servaccount_fk=pa.uid and k.status=1 and btrim(k.secret)<>'');
insert into aiservice values (1,'Provider A',1),(2,'Provider B',1),(3,'Retired provider',3);
insert into aimodel values (1,1),(2,2),(3,3);
insert into modeldeployment values (1,1,1,'wire','lab.fixture','',1),(2,2,2,'wire2','lab.fixture','',2),(3,3,3,'retired','lab.fixture','',3);
insert into servfunction values (1,1,'generate',1),(2,2,'message',1),(3,3,'retired',3);
insert into deploymentcap values (9007199254740993,1,1,1,'generate',1),(2,2,2,2,'message',2),(3,3,3,3,'retired',3);
insert into servaccount values (1,1,'Ready account',1,1),(2,2,'Disabled account',1,2),(3,1,'OAuth account',2,1),(4,3,'Retired account',1,3),(5,1,'Ambiguous account',1,1);
insert into servauth values (1,'fixture-only',1),(2,'fixture-only',1),(5,'fixture-a',1),(5,'fixture-b',1);
