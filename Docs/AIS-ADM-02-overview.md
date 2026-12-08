# AIS-ADM-02 — Overview and consolidated operational intelligence

**Revision:** 0.2 · 7 December 2026  
**Status:** Implementation source for team integration; live qualification pending.

## 1. Objective and scope

Give the operator a high-level, current view of observed AI Server activity and configuration without requiring knowledge of the SQL schema. Administrative catalogues remain the primary place for configuration; Overview provides direct navigation to relevant catalogues. The remaining administrative write workflows, resource consumption statistics, inference results, and comparative analysis are outside this workstream.

CTO decisions retained: direct Native SQL against AI Server, no management API until feature validation, no new security enforcement, no index/performance work. The application does not create a separate data store. This workstream is read-only.

## 2. Inspected implementation baseline

- `whatsupfudd/ai_srvadmin` `c22c938eba2dfb2342b25afe175c80a880d35ebf`: `Docs/AIS-ADM-001-architecture.md`, `Native/package.yaml`, `Native/.../{Ops,ModulesDef,Types,Statements,Read}.hs`, `Wapp/wapp/{DynRoutes,AiSrvAdmin/Pages/Home,AiSrvAdmin/Actions/Catalogue,AiSrvAdmin/Components/Ui,AiSrvAdmin/Domain/Catalogue}.elm`, CSS, `.ex`, contract tests and Lab.
- `whatsupfudd/ai_server` `5bcd60284593e9ec5e2a28fe206681b60765d78d`: `Support/model_1.sql`, `001_sc_structured_request.sql`, `002_ais_resource_catalogue.sql`, `src/DB/Opers.hs` (`endTransaction`, `commitInvocationResult`, `getResponse`), `src/Service/StructuredOpenAI.hs` (reserve/read/expire/settle), `src/Service/Opers.hs` (invocation execution and failure persistence).
- Fuddle and Native migration guides and EBG development guide carried over from ADM-00/01; reuse integrated scaffold and existing `Html.Htmx` `invokeWithSwap` outerHTML contract. No invented HTTP or socket layer.

The checked repository versions contain EXP-01. No EXP-02 usage-population contract assumed. No inference was executed in the preparation of this deliverable.

## 3. User experience

Overview is a new working destination in the existing Intelligence navigation; the default admin landing page remains unchanged. At the top: Overview, period, refresh and as-of time. Two adjacent ledger panels provide requests and observed outcomes. The user can change the period without scrolling to find the results. A grouped two-series bar display provides a common count scale, not a sum across ledgers. UTC time labels and an exact-count table are available locally. On small screens the panels stack, chart and table have local horizontal scroll, and the rest of the page reflows. Provider activity and current catalogue follow the attention panel. Both themes use existing palette and status conventions; purple distinguishes the structured ledger from cyan invocations. No browser application-data model, chart library, polling or DOM builder.

## 4. Operational semantics

### 4.1 Time and cohorts

A single PostgreSQL statement uses `statement_timestamp()` as the common snapshot clock. A requested period is one of 1h, 24h, 7d, 30d (exact elapsed durations 1, 24, 168, 720 hours). The cohort consists of records **submitted in [start,asOf)**. Outcome is evaluated from visible evidence as of this read; not a count of completions that happened within the interval. Future-dated requests and future legacy events are excluded. This is a current cohort snapshot, not historical time-travel reconstruction. Exact times are serialized in UTC with microseconds; header abbreviates to seconds, disclosure and bucket table retain full precision.

`crequest.created_at`, `reqexec.created_at`, `cresponse.created_at` are timestamp without time zone, with schema defaults `now()`. Their conversion uses `current_setting('TimeZone')` of the database connection as the interpretation zone. The displayed methodology identifies that zone. This is an explicit assumption that writer and reader sessions used the same zone; verify it with the team. Mixed historical writer zones or ambiguous local times cannot be reconstructed from the legacy schema. SC timestamps are timestamptz and are used directly. No rewriting history. All duration arithmetic uses elapsed hours/seconds, not local calendar days.

### 4.2 Ordinary invocation ledger

One logical request per `crequest.uid`, independent of number of response, log or linked asset rows. Classification:

| Priority | Evidence | UI outcome |
|---|---|---|
| 1 | Any recorded cresponse before as-of | Response recorded |
| 2 | No response; latest terminal evidence kind 5 | Error |
| 3 | No response; latest terminal evidence kind 4 | Timeout |
| 4 | None of the above | Unresolved |

Latest terminal evidence uses timestamp then `reqexec.uid` descending. Kind 1 is not reliable completion evidence: schema comments call it submission, while actual `endTransaction CompletedTS` and `commitInvocationResult` write 1 for completion. Kind 2 reply without a response and kind 3 replay likewise do not establish persisted result success. A response wins over earlier error/timeout evidence (not a count of attempts); attempt analysis is deferred. Unknown legacy log kinds are not invented as new outcomes. The four classes partition the cohort. Response share = responses/(responses+errors+timeouts), rounded to one decimal; null if denominator zero. It is not provider SLA or all-request success probability.

### 4.3 Structured ledger

One row per `sc_structured_request` (unique request ID). Distinct completed/failed/unknown states as stored; recorded running is split by deadline (unexpired versus passed). The code in `StructuredOpenAI.readStmt` already projects a past-deadline running record as unknown; the dashboard displays `Deadline passed` separately from persisted unknown to make the difference visible without performing `expireStmt` or any write. Completed share = completed/(completed+failed), excluding unknown, running and overdue; null if denominator zero. The five classes partition the cohort.

No cross-ledger deduplication or addition: there is no authoritative linkage between them in the inspected schema. A single UI rate across both would be misleading. Raw result bodies, user prompts and credentials are not returned by this view.

### 4.4 Activity buckets

| Range | Buckets | Interval |
|---|---:|---|
| 1h | 12 | 5 minutes |
| 24h | 24 | 1 hour |
| 7d | 7 | 24 hours |
| 30d | 30 | 24 hours |

Buckets are contiguous rolling intervals starting at the exact cohort boundary, not calendar-aligned. Count submissions, not events. Zero-filled intervals are generated on the server. The sum of each series equals that ledger's total; chart uses one common zero baseline and a maximum across individual bucket counts. Exact data remain strings; only visual height is approximate floating point in server-side Elm.

### 4.5 Provider activity

Group by provider label and attribution basis. Prefer recorded `resource_snapshot.provider`. For legacy rows without a snapshot provider, use the current `servfunction.function_eid` association (actual column is `servfunction.eid`, joined from `crequest.function_eid`) to `aiservice`, labeled **Current function mapping** rather than historical provenance. For structured rows no equivalent fallback is assumed. Missing label/mapping uses explicit Unattributed group. Distinct bases are not silently merged. Group counts reconcile to the individual ledger totals. This is an alphabetic high-level count view; provider ranking, optimization, provider-ID reconciliation and request detail belong to later workstreams. Configuration labels are not live service health.

### 4.6 Current inventory and attention

Enabled provider/model/deployment/consumer/grant counts use each table's status=1. A deployment enabled does not mean all prerequisites are eligible. Eligible grants count `ais_resource_description`; enabled-but-ineligible grants are status=1 rows absent from that view. Credential issue count = enabled provider accounts with unsupported authmethod (not 1), not exactly one active `servauth`, or no nonempty active secret. This follows the inspected resource eligibility logic; it is a configuration check, not validation of a key against the external service. Only aggregate counts return, no key values. Unresolved ordinary invocations and recorded running / overdue structured requests are all-history as-of counts, distinct from the selected period. Old historical unresolved requests may remain indefinitely. Never call them an actual live queue or currently executing jobs. No provider calls, job actions, settlements or configuration changes occur.

## 5. Architecture and operations

`Overview.Types` owns period and typed records; `Overview.Statements` owns the parameterized query; `Overview.Read` uses the supplied pool and decodes the JSON-text projection into `Overview`. Ops serializes `ok/data` or `ok:false/code/message`. Fuddle decodes typed values, renders panels and chart geometry via `Html.String`, and returns HTML. Existing YAML registration and EasyWordy runtime deliver fragments. SQL is one read statement, giving a consistent statement-level MVCC view for configuration and both ledgers. No caching, optimization, schema additions or package dependency changes.

| Control | Fuddle action | Native package / action | Continuation | Swap target |
|---|---|---|---|---|
| Overview navigation | aisOverview | aisrvadmin.app / getOverview | aisOverview.loaded | #ais-workspace outerHTML |
| Period buttons / refresh / error retry | aisRefreshOverview | aisrvadmin.app / getOverview | aisRefreshOverview.loaded | #ais-overview-content outerHTML |
| Catalogue shortcut | aisBrowse | existing listCatalogue | aisBrowse.loaded | #ais-workspace outerHTML |
| Exact counts/methodology | native HTML details | none | none | none |
| Theme | existing local JS | none | none | none |

`aisOverview` returns the outer `Ui.region` wrapper containing the overview child. `aisRefreshOverview` returns just that child, including its stable ID, so a late refresh does not target an unrelated catalogue region. Both error paths preserve the correct wrapper. The actual host behavior for missing targets, in-flight navigation, re-entry and out-of-order replies must be tested; no claim of universal correlation or cancellation. In this initial version use explicit refresh and period clicks only. Automatic polling was intentionally not activated; it can be added after transport behavior is established, without changing the Native operation.

### 5.1 Request and result contract

`{"period":"24h"}` (required string, strict enum). Native returns `{"ok":true,"data":{period,windowStart,asOf,legacyTimeZone,invocations,structured,inventory,outstanding,buckets,providers}}`. All nonnegative counts are decimal strings; `invSuccessPct` and `scSuccessPct` are decimal strings or null. Timestamp strings are ISO 8601 UTC, and the time zone is text. Provider basis is `snapshot`, `current_function`, or `unknown`. See `tests/fixtures/overview.json` and Haskell/Elm types for every field. Contract test checks SQL, Haskell and Elm keys. Database diagnostics follow existing sandbox convention. `invalid_request`, `database_error`, `invalid_projection`, host and unexpected-result failures are visible rather than pretending to be an empty result.

## 6. Deferred decisions

- No automatic refresh/polling, no SLA, no performance promise, no index/migration, no auth changes, no management API; these are purposeful early-stage choices.
- No token, usage, cost, generation time, asset size metrics; precise accounting and timing belong to ADM-07/08, result exploration to ADM-03/09, analytics to later ADM-08/10. No unpriced placeholders with zero cost.
- No changes to the original prototype, configuration, page publication key or shared scaffolding. Keep administrative landing as agreed. Only requested ADM-02 is implemented; ADM-04/05/06 retain independent scope.
- Confirm DB time-zone convention, actual schema and live WebSocket refresh behavior during acceptance. Review the classification policy with the CTO if historical failure-before-reply semantics should differ.
