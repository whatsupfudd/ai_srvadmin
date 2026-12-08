-- Temp relations shadow AI Server tables; all work rolled back by driver.
SET LOCAL TIME ZONE 'UTC';
CREATE TEMP TABLE aiservice (uid int PRIMARY KEY, eid uuid NOT NULL, name text NOT NULL);
CREATE TEMP TABLE servfunction (uid int PRIMARY KEY, eid uuid UNIQUE NOT NULL, aiservice_fk int NOT NULL, label text NOT NULL);
CREATE TEMP TABLE modeldeployment (uid bigint PRIMARY KEY, eid uuid NOT NULL, wire_model text NOT NULL, aiservice_fk int NOT NULL);
CREATE TEMP TABLE deploymentcap (uid bigint PRIMARY KEY, deployment_fk bigint NOT NULL, aiservice_fk int NOT NULL, function_fk int NOT NULL, capability text NOT NULL);
CREATE TEMP TABLE crequest (uid int PRIMARY KEY, function_eid uuid NOT NULL, created_at timestamp NOT NULL, resource_snapshot jsonb);
CREATE TEMP TABLE cresponse (uid int PRIMARY KEY, crequest_fk int NOT NULL, created_at timestamp NOT NULL);
CREATE TEMP TABLE providerusage (request_fk int UNIQUE NOT NULL, input_tokens bigint, cached_input_tokens bigint, output_tokens bigint, created_at timestamptz NOT NULL);
CREATE TEMP TABLE sc_structured_request (request_id uuid PRIMARY KEY, created_at timestamptz NOT NULL, completed_at timestamptz, state text NOT NULL, resource_snapshot jsonb);
CREATE TEMP TABLE asset (uid int PRIMARY KEY, size bigint NOT NULL, created_at timestamp NOT NULL);
CREATE TEMP TABLE assetresponselink (uid int PRIMARY KEY, response_fk int NOT NULL, asset_fk int NOT NULL, created_at timestamp NOT NULL);
-- The driver creates a temporary rate table from the actual migration next.
INSERT INTO aiservice VALUES (1,'10000000-0000-0000-0000-000000000001','Current provider');
INSERT INTO servfunction VALUES (1,'20000000-0000-0000-0000-000000000001',1,'message'),(2,'20000000-0000-0000-0000-000000000002',1,'other');
INSERT INTO modeldeployment VALUES (1,'30000000-0000-0000-0000-000000000001','lab',1);
INSERT INTO deploymentcap VALUES (9007199254740993,1,1,1,'generate'),(2,1,1,2,'other');
-- Create immutable historical snapshot labels different from current provider.
INSERT INTO crequest (uid,function_eid,created_at,resource_snapshot)
SELECT n, CASE WHEN n=3 THEN '20000000-0000-0000-0000-000000000002'::uuid ELSE '20000000-0000-0000-0000-000000000001'::uuid END,
  (now() at time zone 'UTC') + CASE WHEN n=7 THEN interval '-40 days' WHEN n=8 THEN interval '1 day' WHEN n IN (1,2,9) THEN interval '-3 days' ELSE interval '-2 hours' END,
  CASE WHEN n=4 THEN NULL ELSE jsonb_build_object('provider','Historical provider','providerId','10000000-0000-0000-0000-000000000001','deploymentId','30000000-0000-0000-0000-000000000001','functionId',CASE WHEN n=3 THEN '20000000-0000-0000-0000-000000000002' ELSE '20000000-0000-0000-0000-000000000001' END,'capability',CASE WHEN n=3 THEN 'other' ELSE 'generate' END) END
FROM generate_series(1,10) AS g(n);
INSERT INTO providerusage VALUES
 (1,1000,200,500,now()-interval '1 hour'),(2,1000,NULL,500,now()-interval '1 hour'),
 (3,9007199254740993,NULL,0,now()-interval '1 hour'),(4,NULL,0,8,now()-interval '1 hour'),
 (5,100,0,10,now()-interval '1 hour'),(9,0,NULL,0,now()-interval '1 hour'),
 (10,1,0,1,now()+interval '1 day');
INSERT INTO cresponse SELECT 1,uid,created_at+interval '2 seconds' FROM crequest WHERE uid=1;
INSERT INTO cresponse SELECT 2,uid,created_at+interval '3 seconds' FROM crequest WHERE uid=1;
INSERT INTO cresponse SELECT 3,uid,created_at-interval '1 second' FROM crequest WHERE uid=3;
INSERT INTO cresponse SELECT 4,uid,created_at FROM crequest WHERE uid=9;
INSERT INTO cresponse SELECT 5,uid,now()+interval '1 day' FROM crequest WHERE uid=10;
INSERT INTO sc_structured_request VALUES
 ('40000000-0000-0000-0000-000000000001',now()-interval '1 hour',now()-interval '1 hour'+interval '4 seconds','completed',NULL),
 ('40000000-0000-0000-0000-000000000002',now()-interval '1 hour',NULL,'running',NULL),
 ('40000000-0000-0000-0000-000000000003',now()-interval '1 hour',now()-interval '1 hour'+interval '1 second','failed',NULL);
INSERT INTO asset VALUES (1,100,now()-interval '1 hour'),(2,300,now()-interval '1 hour');
INSERT INTO assetresponselink VALUES (1,1,1,now()-interval '1 hour'),(2,2,1,now()-interval '1 hour'),(3,1,2,now()-interval '1 hour'),(4,5,2,now()-interval '1 hour');
