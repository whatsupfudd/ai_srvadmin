-- Session-local schema and data. Executed within a transaction by qualify_09.
set local timezone='UTC';
create temp table account (uid int primary key,name text not null);
create temp table crequest (uid int primary key,eid uuid not null,account_fk int not null references account(uid),resource_snapshot jsonb);
create temp table cresponse (uid int primary key,eid uuid not null,crequest_fk int not null references crequest(uid));
create temp table asset (
  uid int primary key,eid uuid not null,created_at timestamp not null default now(),status int not null default 1,
  name text,description text,contenttype varchar(255),size bigint not null,version int not null default 1,notes text
);
create temp table assetresponselink (
  uid int primary key,asset_fk int not null references asset(uid),response_fk int not null references cresponse(uid),
  created_at timestamp not null default now(),status int not null default 1
);
insert into account (uid,name) values (1,'Lab consumer'),(2,'Other consumer');
-- Duplicate public UUID intentionally tests the distinction between record and public identity.
insert into crequest (uid,eid,account_fk,resource_snapshot) values
  (1,'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',1,'{"provider":"Original provider"}'),
  (2,'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',2,null);
insert into cresponse (uid,eid,crequest_fk) values
  (1,'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',1),
  (2,'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',2);
insert into asset (uid,eid,status,name,description,contenttype,size,version,notes) values
  (1,'cccccccc-cccc-cccc-cccc-ccccccccccc1',1,'Large % image','Description','image/png',9007199254740993,1,'Note'),
  (2,'cccccccc-cccc-cccc-cccc-ccccccccccc1',2,'Shared UUID',null,'image/png',12,2,null),
  (3,'cccccccc-cccc-cccc-cccc-ccccccccccc3',1,'Zero audio',null,'audio/mpeg',0,1,null),
  (4,'cccccccc-cccc-cccc-cccc-ccccccccccc4',3,'Invalid size',null,null,-1,1,null),
  (5,'cccccccc-cccc-cccc-cccc-ccccccccccc5',1,'Oversized description',repeat('x',4001),'text/html',3,1,null);
-- 23 additional records to force paging. Every one has a different object key.
insert into asset (uid,eid,status,name,contenttype,size)
select i,('dddddddd-dddd-dddd-dddd-'||lpad(i::text,12,'0'))::uuid,1,'Fixture video '||i::text,'video/mp4',10
from generate_series(6,28) as g(i);
-- 55 links for one asset; link UID is the pagination tiebreaker.
insert into assetresponselink (uid,asset_fk,response_fk,status)
select i,1,case when i=55 then 2 else 1 end,case when i=55 then 2 else 1 end
from generate_series(1,55) as g(i);
insert into assetresponselink (uid,asset_fk,response_fk,status) values (56,3,2,2);
