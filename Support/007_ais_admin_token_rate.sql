-- Install once in the AI Server DB/search_path, after EXP-01.
-- A configuration table, not a provider invoice or an execution ledger.
BEGIN;
CREATE TABLE ais_admin_token_rate (
  capability_fk bigint NOT NULL REFERENCES deploymentcap(uid),
  effective_day date NOT NULL,
  mode text NOT NULL CHECK (mode IN ('token','unpriced')),
  currency text NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  input_rate numeric(24,9) NOT NULL CHECK (input_rate >= 0 AND input_rate < 1000000000000),
  cached_rate numeric(24,9) NOT NULL CHECK (cached_rate >= 0 AND cached_rate < 1000000000000),
  output_rate numeric(24,9) NOT NULL CHECK (output_rate >= 0 AND output_rate < 1000000000000),
  source_note text NOT NULL CHECK (btrim(source_note) <> ''),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (capability_fk,effective_day),
  CHECK (mode <> 'unpriced' OR (input_rate=0 AND cached_rate=0 AND output_rate=0))
);
COMMIT;
