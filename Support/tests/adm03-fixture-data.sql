insert into account values(1,'00000000-0000-0000-0000-000000000001','Fixture consumer',1);
insert into aiservice values(1,'10000000-0000-0000-0000-000000000001','Current provider','Fixture description',1);
insert into servfunction values(1,'20000000-0000-0000-0000-000000000001',1,'message','https://example.invalid',1);
insert into servaccount values(1,1,'Fixture account',1);
insert into servauth values(1,1,'FIXTURE-SECRET-DO-NOT-PROJECT');
insert into aimodel values(1,'30000000-0000-0000-0000-000000000001','Dev','Model','r1',1);
insert into modeldeployment values(1,'40000000-0000-0000-0000-000000000001',1,1,'wire-model','test','',1);
insert into deploymentcap values(1,1,1,1,'text-generation','{}',1);
insert into resourcegrant values(1,'50000000-0000-0000-0000-000000000001',1,1,1,1,1000,1);
insert into ais_resource_description values(1);
insert into crequest values
 (1,'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',1,'20000000-0000-0000-0000-000000000001',jsonb_build_object('prompt',repeat('x',9000)),now()-interval '20 minutes',1,'{"provider":"Historical provider","wireModel":"old-wire","functionLabel":"message"}'),
 (2,'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',1,'20000000-0000-0000-0000-000000000001','{}',now()-interval '19 minutes',null,null),
 (3,'cccccccc-cccc-cccc-cccc-cccccccccccc',1,'20000000-0000-0000-0000-000000000001','{}',now()-interval '18 minutes',null,null),
 (4,'dddddddd-dddd-dddd-dddd-dddddddddddd',1,'99999999-9999-9999-9999-999999999999','{}',now()-interval '17 minutes',null,null),
 (5,'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',1,'20000000-0000-0000-0000-000000000001','{}',now()+interval '1 hour',null,null);
insert into reqexec values
 (1,1,now()-interval '20 minutes',1,null), (2,1,now()-interval '20 minutes'+interval '1 second',5,'first attempt failed'),
 (3,2,now()-interval '19 minutes'+interval '1 second',5,'error'), (4,2,now()-interval '19 minutes'+interval '2 seconds',4,'timeout'),
 (5,3,now()-interval '18 minutes',1,null), (6,3,now()-interval '18 minutes'+interval '1 second',2,'reply marker without response');
insert into cresponse values
 (1,'a0000000-0000-0000-0000-000000000001',1,now()-interval '20 minutes'+interval '2 seconds',1,repeat('r',5000)),
 (2,'a0000000-0000-0000-0000-000000000002',1,now()-interval '20 minutes'+interval '3 seconds',3,repeat('b',10000)),
 (3,'a0000000-0000-0000-0000-000000000003',3,now()+interval '1 hour',1,'future response');
insert into providerusage values(1,1,'provider-request',9007199254740993,null,0,now()-interval '19 minutes');
insert into asset values(1,'60000000-0000-0000-0000-000000000001','Asset','image/png',9007199254740993,1);
insert into assetresponselink values(1,1,1,now()-interval '19 minutes',1),(2,1,2,now()-interval '19 minutes',2);
insert into sc_structured_request values
 (1,'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','{}','completed',now()-interval '1 minute','{"answer":"fixture"}',null,now()-interval '10 minutes',now()-interval '9 minutes',1,'{"provider":"Historical provider"}'),
 (1,'f0000000-0000-0000-0000-000000000001','{}','running',now()-interval '1 minute',null,null,now()-interval '10 minutes',null,null,null),
 (1,'f0000000-0000-0000-0000-000000000002','{}','running',now()+interval '5 minutes',null,null,now()-interval '10 minutes',null,null,null),
 (1,'f0000000-0000-0000-0000-000000000003','{}','failed',now()-interval '1 minute',null,'fixture-failed',now()-interval '10 minutes',now()-interval '9 minutes',null,null),
 (1,'f0000000-0000-0000-0000-000000000004','{}','unknown',now()-interval '1 minute',null,'fixture-unknown',now()-interval '10 minutes',now()-interval '9 minutes',null,null);
-- More than a page, identical timestamps. Tiebreaker must prevent duplicates.
insert into crequest select i,('70000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,1,'20000000-0000-0000-0000-000000000001','{}',now()-interval '5 minutes',null,null from generate_series(101,125) g(i);
