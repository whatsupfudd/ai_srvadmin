# AiSrvAdmin — architecture and revised implementation plan
AIS-ADM-00/01 · 0.1 · 2026-12-07

## CTO decisions (superseding AIS-ADM-001 draft)
- Direct Native Hasql reads and writes against AI Server PostgreSQL; no management API yet. Keep SQL and domain operations separate from ABI and UI so the latter survive future API migration.
- First stabilise administration, then dashboard, consumption statistics, result introspection, and finally analysis/optimisation.
- No application access enforcement, RLS, audit requirement, principal propagation or security work in early development; use the development sandbox. Shared EasyWordy session scaffolding remains unchanged in purpose solely to obtain the existing WebSocket connection. No claim of authorization is made.
- No PostgreSQL indexing, materialised aggregates, performance targets or tuning until the feature set and UI/UX are stable. Ordinary typed input and database constraints are retained for functional correctness, not an extra security workstream.

## Source baseline
- ai_server tree 5bcd60284593e9ec5e2a28fe206681b60765d78d, Support/model_1.sql, 001_sc_structured_request.sql, 002_ais_resource_catalogue.sql, ais01 provisioning scripts, Service.Catalog, Service.Authorization.
- agch_ateventure tree 5ab8d93e5da977c5ddbb3eaf52e823d6dbc65f63: RootLayout, MainFrame, Config, BuildPage, DynRoutes, elm.json, Native package/stack/ModulesDef and YAML.
- EW-FUDD-DEV-01 ed 3.0, EW-FUDD-DEV-02 ed 1.0, EBG-IP-GUIDE-001 rev 1.0.
- fd_earlysup Html/Htmx.elm and FunctionRouter.elm checked; invokeWithSwap sets outerHTML. Existing runtime must be qualified in workspace.

## Execution
BuildPage -> shared RootLayout and MainFrame -> page shell. Explicit load after existing runtime opens mainContainer. Browser Html.Htmx -> EasyWordy websocket -> DynRoutes -> ExecNative -> registered Native function -> host-provided AI Server pool -> parameterised Hasql statement -> typed JSON -> continuation -> Forward complete #ais-workspace HTML. No AJAX API, new WebSocket, browser domain data or browser rendering. Theme is the only application JS state. Browser's disclosure controls are native HTML. No DB schema modifications required by this release. All reads use existing authoritative schema. Native inputs and projection types form the future API migration boundary.

## Revised sequence (retain existing identifiers, change scheduling)
| Phase | Workstreams | Scope and gate |
|---|---|---|
| Foundation | 00 + 01 | This package: usable scaffolding, design, catalogue reads, provider create/edit slice; live qualification by team |
| Administration | 04 -> 05 -> 06 | Provider accounts/credentials/functions; models/deployments/capabilities; consumers/authentication/grants. Replace provisioning SQL journeys. |
| High-level dashboard | 02 | Counts, observed outcomes, outstanding, high-level providers and dates. |
| Consumption | 07 -> 08 (statistics subset) | Requests, input/output/cache tokens, cost where known, request/response elapsed time, asset sizes. Rate cards only where necessary; budgets later. |
| Introspection | 03 -> 09 | Request/response results, parameters, media previews/downloads; actual recorded lifecycle. |
| Insight analysis | 08 (analysis subset) -> 10 | Grouping, temporal activity, popularity, cost/speed comparisons, observed health, optional live operations when supported. |
| Consolidation after validation | 11 -> 12 | Transpose validated domain logic into AI Server management modules/API; Wapp Native becomes API adapter; authority and performance qualification. |

## Boundary for migration
The Haskell `Types`, `Statements`, `Read`, `Write`, `Ops`, `ModulesDef` separation is intentional. Move domain operations and SQL into AI Server after acceptance. Keep catalogue/command/result JSON contracts or version them. Replace the Read/Write invocation path behind Ops with typed API client; Fuddle action and target remain identical. Do not make a parallel persistence schema or admin API now.

## Current slice semantics
Provider dispatch name is immutable after creation because legacy adapters select by name. Description/status editable, new provider defaults disabled in UI. No implicit credential, grant or supported adapter creation; provider status is catalogue activation not health. Duplicate provider insert returns conflict; edit uses UUID and exact name. A single SQL statement performs each write, no split transaction; no optimistic revision locking yet (last write wins). No physical deletion. Provider write success returns committed row; reload obtains full list. Other catalogues are read-only for this release. Grant eligibility is membership of ais_resource_description, not proof an adapter can execute, nor proof of live credentials. Integer internal IDs travel as text. No secret columns selected. Legacy historical inference rows may lack resource provenance. SQL diagnostics displayed for developer debugging (test environment only).

## Future consumption semantics
Requests = logical crequest rows in interval, with separate sc_structured_request ledger reporting until linkage/deduplication established. Time range [start,end), UTC after verifying legacy timestamp storage convention. Request/response total time = earliest successful cresponse.created_at minus crequest.created_at (define failed separately; no invented provider-only speed). Outstanding = no recorded terminal outcome, not necessarily running. Tokens = nullable providerusage dimensions with per-dimension coverage, no summation of absent as zero. Costs = exact decimal and explicit currency, provider-reported/calculated/unknown separately; no price inferred from pricingrule text. Assets = unique asset UID bytes; association count separate; do not double count linked assets. Grouping uses historical snapshots, unknown attribution bucket, never silently reassign history to latest configuration. Validate actual EXP-02 integration before implementing its usage contract.
