-- Extend the existing ADM-07 temporary fixture; no production data writes.
CREATE TEMP TABLE account (uid int PRIMARY KEY, name text NOT NULL, status int NOT NULL);
INSERT INTO account VALUES (1,'Consumer A',1),(2,'Consumer B',1),(3,'Unused consumer',2);
ALTER TABLE crequest ADD COLUMN eid uuid;
ALTER TABLE crequest ADD COLUMN account_fk int;
UPDATE crequest SET eid=md5(uid::text)::uuid,account_fk=CASE WHEN uid=3 THEN 2 ELSE 1 END;
ALTER TABLE crequest ALTER COLUMN eid SET NOT NULL;
ALTER TABLE crequest ALTER COLUMN account_fk SET NOT NULL;
ALTER TABLE sc_structured_request ADD COLUMN account_fk int NOT NULL DEFAULT 1;
UPDATE crequest SET resource_snapshot=resource_snapshot || jsonb_build_object(
  'modelId','50000000-0000-0000-0000-000000000001','developer','Fixture developer',
  'model','Fixture model','revision','r1','wireModel','fixture-wire','protocol','fixture.protocol')
WHERE resource_snapshot IS NOT NULL;
UPDATE sc_structured_request SET resource_snapshot=jsonb_build_object(
  'modelId','50000000-0000-0000-0000-000000000001','developer','Fixture developer',
  'model','Fixture model','revision','r1','provider','Historical provider','providerId','10000000-0000-0000-0000-000000000001',
  'deploymentId','30000000-0000-0000-0000-000000000001','wireModel','fixture-wire','protocol','fixture.protocol');
