\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM ais_resource_description WHERE description->>'provider'='ais-adm-lab') <> 1 THEN RAISE EXCEPTION 'lab grant mismatch'; END IF;
  IF (SELECT count(*) FROM crequest r JOIN account a ON a.uid=r.account_fk WHERE a.name='ais-adm-lab-consumer') <> 1 THEN RAISE EXCEPTION 'lab request mismatch'; END IF;
  IF (SELECT count(*) FROM providerusage u JOIN crequest r ON r.uid=u.request_fk JOIN account a ON a.uid=r.account_fk WHERE a.name='ais-adm-lab-consumer' AND u.input_tokens=100 AND u.output_tokens=20) <> 1 THEN RAISE EXCEPTION 'lab usage mismatch'; END IF;
  UPDATE aiservice SET status=2 WHERE name='ais-adm-lab';
  IF EXISTS(SELECT 1 FROM ais_resource_description WHERE description->>'provider'='ais-adm-lab') THEN RAISE EXCEPTION 'disabled provider still eligible'; END IF;
  UPDATE aiservice SET status=1 WHERE name='ais-adm-lab';
END $$;
ROLLBACK;
