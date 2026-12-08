# AIS-ADM-03 — Activity explorer and request introspection

## Scope and continuity

Maintain direct Native reads of AI Server PostgreSQL, typed Aeson/Fuddle projections, existing EasyWordy WebSocket and server-side HTML. No management API, authorization work, database schema/index change, caching, aggregation performance qualification, or provider operations. AIS-ADM-02 remains the authority for outcome definitions. Repository baselines: AiSrvAdmin tree b7d9124f2fdae001112028ea561cd62d1e9fe3b9; AI Server tree 5bcd60284593e9ec5e2a28fe206681b60765d78d. Inspected `Support/model_1.sql`, `001_sc_structured_request.sql`, `002_ais_resource_catalogue.sql`, `src/DB/Opers.hs`, the integrated overview statement, Native ABI, navigation, existing UI and router.

## Provisioning information architecture

```
Provisioning
  Providers
    <provider>
      Configure provider
      Provider accounts
        <provider account> — credential-record count
      Service functions
        <function>
      Model deployments
        <deployment> — shared model identity / protocol / region
          <capability> — function + constraints
  Model identities
    <developer / model / revision>
  Consumers
    <consumer>
      <resource grant> — provider / deployment / capability / account / cap / eligibility
```

The relational query emits a flat list of parent-keyed nodes, with kind, identity, label, detail and nullable status. The Fuddle rendering groups by parent using a Dict, traverses at most eight levels, and emits nested native HTML disclosure elements. The provider group is initially expanded; individual provider nodes and other roots are collapsed. Each provider's existing register/configure form invokes the unchanged saveProvider Native operation. Committed changes return an acknowledgement (no potentially failing follow-up read after write), and Return to provisioning reloads the entire tree. The existing flat catalogue browse route is retained for backward compatibility but removed from normal primary navigation and overview shortcuts. The tree does not assert exclusive ownership of a model by a provider; a deployment refers to its shared model identity. Grant eligibility is membership in ais_resource_description. Credentials are counted, not projected, and no secret is read by this tree query. No new create/edit functionality for non-provider records; these belong to 04–06. Entire tree is generated in one statement, acceptable in the current development sandbox; future lazy-loading can keep the node contract.

## Activity list

Default: both ledgers, 24h, all outcomes, empty search. 1h / 24h / 7d / 30d / all history. Rolling elapsed windows: start inclusive, observed time exclusive. Legacy timestamps interpreted with current PostgreSQL session TimeZone, converted to UTC; match the AI Server writer convention. Structured timestamps already timezone-aware. Case-insensitive literal substring search across external UUID, provider, current consumer name, snapshot model and function label; no SQL wildcard interpretation. Blank search is trimmed, limit 200 characters. Search is not a full-text payload search, nor an exact provider-ID selector. A UUID search across both ledgers can find two independent records.

Ordering: `submitted DESC, entry_key DESC`, where entry key is `i:<positive int32 internal uid>` or `s:<structured UUID>`. The ordinary public request UUID remains visible; internal UID avoids ambiguity from a legacy nonunique eid column. Structured UUID is unique by installed schema. Cursor includes the last visible row's exact UTC timestamp and ledger-qualified key. Fetch 21 records, return 20, expose `hasMore` only; no fake total count or offset. Older requests advances keyset; Refresh newest/Back to newest resets cursor with the existing filter. Applying filters starts a new traversal. Cursor is validated by the Native decoder; SQL values are bound via a single encoded JSON text parameter.

Each read obtains a fresh statement timestamp. Cursor traversal is deterministic for a stable cohort, but not a frozen multi-page transaction: new backdated requests or changing outcomes may alter membership; rolling window advances. Newer arrivals do not appear below the cursor unless backdated. This is intentionally a live explorer; no immutable history/export contract. No cross-ledger deduplication, aggregate total, or combined success rate. The list does not select request/response content.

### Classification (same semantics as 02)

Invocation: recorded response before statement timestamp takes precedence over any error/timeout; otherwise most recent kind 4/5 ordered by event timestamp and uid determines timeout/error. Kind 1 is ambiguous in actual DB.Opers implementation, kind 2 does not by itself establish a stored response; all other cases unresolved. Multiple responses still one logical row. Future-dated submissions excluded; future-dated ordinary responses/events excluded. Unresolved does not mean active/running.

Structured: preserve `completed`, `failed`, `unknown`; `running` is recorded running, with deadline passed mapped to `overdue` for observation only. Do not update the ledger. Recorded states reflect current DB state (not reconstructable historical as-of states).

Provider name from resource_snapshot when present; ordinary fallback current function mapping; otherwise Unattributed. Structured fallback unavailable. Model is snapshot wireModel or Unknown. Consumer name is the present-day account name; function label prefers snapshot then current function. Snapshot preserved and separately inspectable. Do not equate current names with historic identity.

## Detail inspector

Selected record loaded by qualified key, using a separate read-only statement. Entry summary and all projections share statement snapshot. List remains visible; filtering/paging clears detail. Details are not fetched for unselected rows. No raw provider credential, object payload or binary is returned. Arbitrary stored user request/result text may contain sensitive user data: this is intentionally development-sandbox inspection, not a production authorization feature.

| Field | Semantics / limit |
|---|---|
| Request body/params | Text preview of recorded JSON, 8,000 characters |
| Resource snapshot | Text preview of recorded JSON, 8,000 characters; absent is null |
| Grant ref | Internal bigint as decimal string, nullable |
| Invocation events | Earliest 50 ordered timestamp/uid; notes 2,000 chars; total count |
| Invocation responses | Earliest 20 ordered timestamp/uid; each text preview 4,000 chars; kind 3 base64 entirely omitted; total count |
| Structured result | 8,000-character text preview; actual failure code/deadline/settlement |
| Asset associations | First 50 link UIDs; identity, name (240 chars), type, size bytes, linked response, asset/link status; total association count, not unique assets |
| Usage | Existing providerusage row only; nullable input/output/cache token counts, provider request ID (500 chars); absent row remains null; no invented costs |
| Elapsed time | Milliseconds to earliest recorded ordinary response or recorded SC settlement; missing/negative interval null; not provider-only time; no inferred failure duration for ordinary requests |

Text preview metadata gives original character length, truncation and omission flags. Text is rendered as escaped Html.String text in `<pre>`, not interpreted markup, JSON viewer JS, media object or data URL. Structured result/body may itself contain base64 as arbitrary JSON text, but remains a bounded inert text preview; only explicit ordinary response kind 3 is fully omitted. Per-request response content, event counts, metadata and usage support diagnosis, not bulk resource accounting. Structured ledger has no authoritative ordinary asset/usage/event link: none is inferred. Full asset access/download is ADM09; detailed consumption/prices are ADM07/08. No cancellation/replay, request submission, or status modification in this workstream.

## Contracts and transport

`aisrvadmin.app.listActivity` takes `ActivityQuery` (period, ledger, outcome, search, cursorTime, cursorKey); optional fields default in Native. `getRequestDetail` takes `entryKey` (ledger-scoped internal identity); `getProvisionTree` takes `{}`. All respond `{ok:true,data:...}` or `{ok:false,code,message}` using existing `Failure`. SQL projection decoded to explicit Haskell types before re-encoding; Fuddle decodes typed records before producing complete HTML. All bigint values and counts serialized as decimal strings. Errors return appropriate region, no fabricated data.

| Route | Native | HTML outer swap |
|---|---|---|
| aisProvision | getProvisionTree | #ais-workspace |
| aisActivity | listActivity | #ais-workspace |
| aisActivityFilter | listActivity | #ais-activity-content |
| aisActivityPage | listActivity | #ais-activity-content |
| aisRequestDetail | getRequestDetail | #ais-activity-detail |

Every continuation is `loaded` registered under its own route. Existing `aisOverview`/`aisRefreshOverview` and catalogue routes preserved. Activity filter uses `R.formParamsP`, others use `R.hxParamsP` (provision has no input); no REST fetch, new WebSocket, browser-side data transformations or duplicate hx-swap. Overview links preserve selected period for general activity, and use all history for overdue/unresolved drill-through. Inspector scoped to activity, reducing late swaps after navigating elsewhere; rapid same-target swaps may still arrive out of order. Qualify runtime ordering, including a list replacement while detail is pending. Browser-only MutationObserver focuses/scrolls a newly swapped inspector on narrow layouts. No application state or client-side API logic.

## Decisions / deferred work

1. Provider-based tree plus global model and consumer branches; model identities are not duplicated as owned objects. Non-provider mutations remain ADM04–06. Existing save acknowledgements reload tree manually.
2. Unified display across separate ledgers, with explicit labels and qualified identities; no deduplication or cross-ledger totals.
3. Live keyset pages rather than frozen snapshot/cursor sessions; all-history search possible. Fixed page size 20.
4. One general literal search field rather than multi-select provider/consumer/model facets; add richer facets once test feedback warrants them. Older page control and Back to newest, no arbitrary page number.
5. Inspector reads bounded evidence and metadata only. Full payload retrieval, object access, analytics and export remain future work.
6. Provider attribution and legacy timezone assumptions inherited from ADM02. Confirm writer/read connection consistency before relying on elapsed times.
7. Mobile scroll assist limited to presentation; desktop split pane. Manual refresh, no polling, no new security or performance enforcement.
8. Existing Python CI utilities left in repository, new workstream uses Haskell scripts only. New static route check supersedes old exact-route assertion. No Git-dependent integration step. Only added direct package dependency is time.
