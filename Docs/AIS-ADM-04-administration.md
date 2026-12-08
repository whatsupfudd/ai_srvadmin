# AIS-ADM-04 — provider, account, credential and service-function administration

Version 0.4.0.0. Baseline: ai_srvadmin tree `f2bcba863975a3f11247b00fceef6ca1944ff42c`; AI Server schema `Support/model_1.sql`, `002_ais_resource_catalogue.sql` and provisioning scripts `ais01_register_provider_account.sql`, `ais01_register_resource.sql` (tree `5bcd60284593e9ec5e2a28fe206681b60765d78d`).

## User workflow

One Provisioning workspace remains the sole top-level administrative entry. Providers retain their existing create/configure forms. Expand a provider, then Provider accounts or Service functions. Add actions are present even for empty branches. Expand an account or function to open its configuration. On wide screens an independent editor occupies the right column; at widths <=1160 px it appears above the tree and is focused/scrolled into view after a swap. Open/close state is maintained while the editor is swapped. Provider save still follows the existing full-workspace acknowledgement path. All changes return a committed acknowledgement, not a follow-up query. Reopen the saved object to see its current editor; reload the tree explicitly to refresh its counts and statuses. Reloading rebuilds its expansion state.

## Visual revision

The prior `.ais-app summary` selector had higher specificity than `.ais-tree-summary` and could override the intended layout. `.ais-app .ais-tree-summary` now explicitly supplies a grid with a chevron, a wrapping title and an aligned state/count column. Native markers are suppressed for tree summaries; one custom chevron indicates disclosure. Nested background cards, repeated outlines, dots and redundant entity-kind labels are removed. Subtle indentation rails show relationships. Root sections are separated by horizontal rules. Type is conveyed by branch names; counts and status do not merge with names. Long IDs and secondary information appear only inside expanded entries. Dark/light themes and Activity/Overview styling are preserved. The supplied `Prototype/provisioning04.html` is a static visual fixture, not a working application or database view.

## Administrative semantics

| Object | Create | Edit | State |
|---|---|---|---|
| Provider | Existing flow | Description; immutable dispatch name | 1/2/3 |
| Provider account | Provider-scoped unique exact name; authmethod 1; disabled default | Name, status; owner and authmethod fixed | 1/2/3 |
| Service function | Provider-scoped unique exact label; disabled default | Endpoint, pricing/privilege text, category JSON array, status; owner and dispatch label fixed | 1/2/3 |
| Credential | Install only if active set empty | Explicit replacement (rotate), or disable entire active set | Active 1; disabled 2, retained history |

Existing OAuth2 and other legacy authentication methods are inspectable and account metadata can be edited. New OAuth2 provisioning/refresh flows are not implemented because the inspected catalogue only admits method 1. Key installation/replacement requires a non-retired provider and account (disabled allowed for staging); disable works even on retired/legacy accounts. Creation under retired providers is rejected. Account and function metadata status changes are independent of credential and grant rows; statuses can be restored deliberately. There is no cascade delete or automatic provider call. Eligibility is recalculated by existing `ais_resource_description` logic. Duplicate historical records are not silently merged. Function label is a dispatch key. Registering it does not implement an adapter. Pricing and privilege rule text is stored verbatim except leading/trailing whitespace; no rule execution or interpretation is introduced.

`servauth` has no primary key. Per-row editing/re-activation would require an identity migration. This version displays label, creation time, status and a nonblank boolean only. Installation rejects a nonempty active set; replacement requires one or more active records, disables all of them and inserts exactly one new nonblank value. This also repairs ambiguous active sets. Disable is idempotent. No existing credential is returned in the editor, tree or success acknowledgement. Existing keys stay in their historical database rows. The new key is sent once through the existing WebSocket form transport. Input is masked; no new JS reads it. The exact entered key is stored, with nonblank/length/NUL validation, not trimmed. Native command types intentionally lack Show. Write errors do not print Hasql parameters. The shared EasyWordy runtime and PostgreSQL logging configuration are outside this workstream; do not use live provider keys in the development sandbox until their handling is qualified. This is functional credential hygiene, not a security enforcement or production hardening feature.

## Native contracts

`getAdminEditor`: `{kind: newAccount|account|newFunction|function, id: decimal-string}`. New target ID identifies the parent provider; existing target ID is the account or function internal serial key. Read projection is a typed `Editor`; identity, provider status, name, method, function configuration and credential metadata are explicit. No schema migration. `saveAdmin`: `operation`, `providerId`, `entityId` (empty on create), plus operation-specific fields:

- `saveAccount`: `name`, `status`.
- `saveFunction`: `name`, `status`, `endpoint`, `pricingRule`, `privilegeRule`, `categories` (JSON array encoded as text).
- `installCredential`, `rotateCredential`: `credentialLabel`, `secret`.
- `disableCredentials`: no additional fields.

IDs must fit positive int4; valid status is 1,2,3. Names bounded at 255/120; function config strings bounded at 4000; categories up to 64 nonblank strings each 1–32 chars; credential label 255, secret 16384 characters. The committed envelope contains only `committedKind`, `committedId`, `committedMessage`. Existing result envelope conventions (`ok`, `data` or `code`, `message`) are retained. No result carries a secret. Editor target `#ais-provision-editor` is distinct from `#ais-workspace` and Activity targets. Same-region concurrent responses are not sequenced; use a single editor interaction at a time until runtime ordering is qualified. Metadata editing remains last-write-wins; not optimistic locking.

## SQL and transaction boundaries

`Admin.Read` executes one typed Hasql-TH projection. `Admin.Write` uses `hasql-transaction` in READ COMMITTED, write mode. Acquire `servaccount` SHARE ROW EXCLUSIVE before account DML; acquire `servfunction` lock before function DML; credential operations lock `servaccount` then `servauth` in the same order as the AI Server registration script. Separate lock and DML statements ensure a fresh snapshot following a lock wait. The credential write statement uses an update/insert CTE, checks the revoked count and condemns the transaction if no valid result is returned. Hasql handles commit/rollback. This is correctness, not performance optimisation. No database schema changes, new API, or provider calls. Scripts/writers not obeying this protocol can still change data after commit; last writer wins. Database connection failure can leave the commit outcome uncertain: reload before retrying.

## Future integration

AIS-ADM-05 extends deployment and capability branches and the shared model identity root. AIS-ADM-06 extends consumer branches and grants. Reuse editor swap and typed Native contract boundaries. The old listCatalogue endpoints remain compatible for existing routes, but no new top-level catalogue menus are added.
