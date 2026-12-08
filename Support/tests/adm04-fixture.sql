-- Shadows the existing AI Server tables for a single transaction. No production writes.
create temp table aiservice(uid int primary key,name text not null,status int not null);
create temp table servaccount(uid serial primary key,service_fk int not null references aiservice(uid),acctname varchar(255) not null,authmethod int not null default 1,status int not null default 1);
create temp table servauth(servaccount_fk int not null references servaccount(uid),status int not null default 1,idlabel text not null,secret text not null,created_at timestamp not null default now());
create temp table servfunction(uid serial primary key,eid uuid not null default gen_random_uuid(),aiservice_fk int not null references aiservice(uid),label text not null,status int not null default 1,endpoint text not null,pricingrule text not null,privilegerule text not null,category varchar(32)[] not null);
insert into aiservice values (1,'Fixture provider',1),(2,'Disabled provider',2),(3,'Retired provider',3);
insert into servaccount(uid,service_fk,acctname,authmethod,status) values (90,1,'Legacy OAuth',2,1),(91,1,'Retired account',1,3),(92,3,'Account of retired provider',1,1);
