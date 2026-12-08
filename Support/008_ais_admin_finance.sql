-- Apply once after 007_ais_admin_token_rate.sql in the AI Server database.
-- Financial observations are derived, not invoice records. No source rows change.
BEGIN;
CREATE TABLE ais_admin_monthly_budget (
  uid bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  month_start date NOT NULL CHECK (extract(day from month_start)=1),
  consumer_fk integer REFERENCES account(uid) CHECK (consumer_fk>0),
  scope_key integer GENERATED ALWAYS AS (coalesce(consumer_fk,0)) STORED,
  currency text NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  amount numeric(24,9) NOT NULL CHECK (amount>0 AND amount<1000000000000),
  warning_percent integer NOT NULL CHECK (warning_percent BETWEEN 1 AND 100),
  status integer NOT NULL DEFAULT 1 CHECK (status IN (1,2)),
  note text NOT NULL CHECK (btrim(note)<>'' AND length(note)<=1000),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE (month_start,scope_key,currency)
);

-- One row per ordinary invocation, at statement observation time. Rates and
-- usage semantics are identical to ADM-07; keep a regression test for parity.
-- No current-grant fallback for pricing. No secrets or payload content exposed.
CREATE VIEW ais_admin_cost_observation AS
WITH
  clock AS (
    SELECT statement_timestamp() AS as_of,current_setting('TimeZone') AS legacy_tz
  )
, observed AS (
    SELECT
      q.uid,q.eid::text AS request_id,q.account_fk AS consumer_id,a.name::text AS consumer_name,
      q.created_at AT TIME ZONE b.legacy_tz AS submitted,b.as_of,
      coalesce(nullif(btrim(q.resource_snapshot->>'provider'),''),p.name,'Unattributed') AS provider_name,
      CASE WHEN nullif(btrim(q.resource_snapshot->>'provider'),'') IS NOT NULL
        THEN 'snapshot' WHEN p.uid IS NOT NULL THEN 'current_function' ELSE 'unknown' END AS provider_basis,
      CASE WHEN nullif(btrim(q.resource_snapshot->>'provider'),'') IS NOT NULL
        THEN coalesce(nullif(q.resource_snapshot->>'providerId',''),btrim(q.resource_snapshot->>'provider'))
        WHEN p.uid IS NOT NULL THEN p.eid::text ELSE '' END AS provider_key,
      coalesce(nullif(q.resource_snapshot->>'modelId',''),'') AS model_key,
      coalesce(nullif(concat_ws(' / ',nullif(q.resource_snapshot->>'developer',''),nullif(q.resource_snapshot->>'model',''),nullif(q.resource_snapshot->>'revision','')),''),'Unattributed model') AS model_name,
      coalesce(nullif(q.resource_snapshot->>'deploymentId',''),'') AS deployment_key,
      case when nullif(q.resource_snapshot->>'deploymentId','') is null and nullif(q.resource_snapshot->>'wireModel','') is null then 'Unattributed deployment' else coalesce(nullif(concat_ws(' / ',nullif(q.resource_snapshot->>'provider',''),nullif(q.resource_snapshot->>'wireModel',''),nullif(q.resource_snapshot->>'protocol',''),nullif(q.resource_snapshot->>'region','')),''),q.resource_snapshot->>'deploymentId','Unattributed deployment') end AS deployment_name,
      coalesce(nullif(q.resource_snapshot->>'capability',''),'') AS capability_name,
      u.request_fk AS usage_id,u.input_tokens,u.cached_input_tokens,u.output_tokens,
      CASE WHEN first_response.response_at >= (q.created_at AT TIME ZONE b.legacy_tz)
        THEN extract(epoch FROM (first_response.response_at-(q.created_at AT TIME ZONE b.legacy_tz)))*1000 END AS elapsed_ms,
      q.resource_snapshot
    FROM crequest q CROSS JOIN clock b
      JOIN account a ON a.uid=q.account_fk
      LEFT JOIN servfunction f ON f.eid=q.function_eid
      LEFT JOIN aiservice p ON p.uid=f.aiservice_fk
      LEFT JOIN providerusage u ON u.request_fk=q.uid AND u.created_at<b.as_of
      LEFT JOIN LATERAL (
        SELECT min(r.created_at AT TIME ZONE b.legacy_tz) AS response_at
        FROM cresponse r WHERE r.crequest_fk=q.uid AND r.created_at AT TIME ZONE b.legacy_tz<b.as_of
      ) first_response ON true
    WHERE q.created_at AT TIME ZONE b.legacy_tz<b.as_of
  )
SELECT
  i.*,r.capability_fk,r.effective_day,r.mode,r.currency,r.input_rate,r.cached_rate,r.output_rate,r.source_note,
  CASE WHEN r.mode='token' AND i.input_tokens IS NOT NULL AND i.output_tokens IS NOT NULL
      AND (i.cached_input_tokens IS NOT NULL OR i.input_tokens=0 OR r.input_rate=r.cached_rate)
    THEN ((i.input_tokens::numeric-coalesce(i.cached_input_tokens,0))*r.input_rate
      + coalesce(i.cached_input_tokens,0)::numeric*r.cached_rate+i.output_tokens::numeric*r.output_rate)*0.000001
    END AS estimate,
  CASE WHEN r.mode IS NULL THEN 'no_applicable_rate'
    WHEN r.mode='unpriced' THEN 'unpriced_interval'
    WHEN i.usage_id IS NULL THEN 'no_usage_record'
    WHEN i.input_tokens IS NULL OR i.output_tokens IS NULL THEN 'missing_input_or_output'
    WHEN i.cached_input_tokens IS NULL AND i.input_tokens<>0 AND r.input_rate<>r.cached_rate THEN 'missing_cache'
    ELSE 'calculated' END AS cost_basis
FROM observed i
  LEFT JOIN LATERAL (
    SELECT x.capability_fk,x.effective_day,x.mode,x.currency,x.input_rate,x.cached_rate,x.output_rate,x.source_note
    FROM deploymentcap c
      JOIN modeldeployment d ON d.uid=c.deployment_fk
      JOIN servfunction f ON f.uid=c.function_fk
      JOIN aiservice p ON p.uid=c.aiservice_fk
      JOIN ais_admin_token_rate x ON x.capability_fk=c.uid
    WHERE d.eid::text=i.resource_snapshot->>'deploymentId'
      AND f.eid::text=i.resource_snapshot->>'functionId'
      AND p.eid::text=i.resource_snapshot->>'providerId'
      AND c.capability=i.resource_snapshot->>'capability'
      AND x.effective_day<=(i.submitted AT TIME ZONE 'UTC')::date
    ORDER BY x.effective_day DESC LIMIT 1
  ) r ON true;
COMMIT;
