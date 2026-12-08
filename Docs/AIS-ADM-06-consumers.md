# AIS-ADM-06 — Consumer, authentication and grant administration

## Source contract

`ai_server`: Support/model_1.sql, Support/002_ais_resource_catalogue.sql, Support/ais01_create_user.sql, Support/ais01_revoke_user.sql, Support/ais01_grant.sql, src/DB/Opers.hs. `account` uid int4, authentication uid int4, cconnection and ccancel session bookkeeping; resourcegrant uid and capability_fk int8, account/provider account/provider int4. `ais_resource_description` is authoritative for effective eligibility. New service tokens follow `ais_` + two hyphenless UUID v4 values, persisted as method 2 SHA256 hex. Method 1 is the legacy exact verifier (not a password hashing implementation); it is inspectable and revocable, never generated here. No new SQL migrations. The SQL style follows the corrected Resource.Statements, notably `insert into account (name,status)` and `on conflict (name) do nothing`, with split clause lines.

## Provisioning workflow

1. Consumers → Register consumer. Login name is fixed; duplicate exact name returns conflict. Default disabled; creation does not issue authentication. Registering enabled does not itself create usable access.
2. Open saved configuration. Issue token if no active authentication records; rotate explicitly if any active record exists. Copy one-time token before navigating. The token exists transiently in the commit reply and DOM, not in subsequent editor data. Existing verifier values and session tokens are not projected. No token is returned for other commands.
3. Enable the account. An explicitly issued token while disabled becomes usable on enabling; revoked credentials never reactivate automatically.
4. Add a resource grant. Select a single contextual capability/provider-account pair. Display includes provider, wire model, capability, provider account, protocol, region and function. Same-provider association enforced again in SQL and composite FKs. Retired ancestors, non-API-key provider accounts and occupied tuples excluded. Pair readiness indicates the current parent statuses and credential predicates, not provider health. Disabled parents or missing credentials allow staged grants; this is deliberately broader than the legacy script (which requires active resources and upserts enabled grants). Actual eligibility for stored grants is obtained from the existing view, not inferred from local status. No implicit upsert. Reopen existing grant to reactivate/update.
5. Set optional positive output ceiling (blank NULL), local grant status. Consumer/capability/provider account associations fixed. Update is scoped to consumer and grant. History and grant records preserved on any parent or grant status change.
6. Suspension (2) or retirement (3) changes account status, revokes every active authentication method and cancels recorded uncancelled sessions in one atomic statement within a transaction. Reenable never restores credentials or sessions. Explicit revoke leaves account status untouched. Explicit cancel leaves credentials untouched. Issue/rotate cancel recorded sessions too, to avoid old sessions reviving after new token issuance. Uncancelled session count is historical, not proof of live connections or unexpired JWTs. Existing in-flight jobs are not cancelled by this Wapp.

## Command contracts

`getConsumerEditor`: {kind,id}, newConsumer/0, consumer/int4, newGrant/int4, grant/int8. IDs are decimal strings. `saveConsumer`: command JSON with operation. All status values numeric 1/2/3 after form decoding.

| Operation | Required fields besides operation |
|---|---|
| createConsumer | name, status |
| setConsumerStatus | consumerId, status |
| issueToken / rotateToken / revokeTokens / cancelSessions | consumerId |
| createGrant | consumerId, choiceId (`capabilityId:providerAccountId`), status, outputLimit (string) |
| updateGrant | consumerId, entityId, status, outputLimit (string) |

Native response `{ok:true,data:{committedKind,committedId,committedMessage,oneTimeToken}}`; `oneTimeToken` is null except successful issuance/rotation. Failures use existing code/message envelope and do not expose query parameters. Failed/missing token acknowledgement may mean a commit occurred: reload and rotate if token was lost. No automatically replayed token operations. The Native types use int4 and int8 exactly for commands and decimal string IDs for projection. Grant update can disable/retire regardless of parent status, and can set enabled even when parent conditions currently prevent eligibility (local configuration, not authorization).

## Transaction boundaries

Consumer status and token/session operations acquire account, authentication, cconnection, ccancel locks in order, in separate statements under READ COMMITTED, before mutation. Token issuance and replacement, previous credential disable, cancellation and token verifier insert are a single SQL statement using DML CTEs. Hasql transaction condemns unparseable/unexpected token reply; commit only returned after pool success. DML CTEs use one statement snapshot and affect existing rows or a distinct newly inserted row. Consumer creation/grant creation/grant update use existing unique/FK constraints and single atomic DML. No production performance tuning, optimistic concurrency, app access enforcement or cross-process login synchronization. Locks serialize these Wapp operations and ordinary conflicting writes, but AI Server login authorization and session insertion occur separately; a concurrent login validated before suspension/rotation might insert after locks release. Existing server per-request checks still apply. Full atomic login/session revocation semantics need later server-side qualification, not claimed here. PostgreSQL UUID generator availability assumed from model_1.sql.

## UI and migration boundary

Existing `#ais-provision-editor`, tree/DOM observer, dark/light theme, HTMX WS routes and `R.Forward` fragments are reused. No new menus or client data processing. Native Consumer.Types/Statements/Read/Write keep the API migration boundary. Explicit reload updates tree snapshot (resets expansion); editor actions preserve tree until reload. One-time token must be copied before any swap. Do not use real credentials until the host logging/transport is qualified. No new CSS/JS or secret YAML. Future management API should return one-time credentials via a suitably controlled channel and carry session revocation semantics into AI Server.
