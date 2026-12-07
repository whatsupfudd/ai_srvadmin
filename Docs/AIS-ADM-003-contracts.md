# Action and Native contracts (v1)

Native deployment identifier `aisrvadmin`, namespace `aisrvadmin.app`, Haskell `aisrvadmin-native`, BuildPage `aisrvadmin`, page artifact `app/index.html`, dynamic artifact `js/dynRouter.js`. UUID matches Config/YAML. All swaps outerHTML of `#ais-workspace`; all branches return the entire wrapper. `Html.Htmx.invokeWithSwap` emits target and outerHTML. Use one deliberate action at a time in this initial sandbox; overlapping response ordering is not qualified. No automatic submission/replay.

| User control | YAML / DynRoutes | Decoder | Native action | Continuation | Data / transaction |
|---|---|---|---|---|---|---|
| Open/reload any catalogue | aisBrowse | hxParamsP catalogue | listCatalogue | aisBrowse.loaded | Fixed typed read for selected catalogue |
| Register provider | aisSaveProvider | formParamsP ProviderInput | saveProvider | aisSaveProvider.loaded | Single INSERT with RETURNING |
| Edit provider | aisSaveProvider | same | saveProvider | aisSaveProvider.loaded | Single UPDATE with RETURNING |
| Future workspace | aisPlanned | hxParamsP section | none | none | Forward pure HTML |
| Theme | none | none | none | none | local visual preference |
| Inspect identity/configure disclosure | none | none | none | none | native HTML disclosure |

Read input: `{ "catalogue": "providers" }` (providers/accounts/functions/models/deployments/capabilities/consumers/grants). Save input: `{ "id": "", "name": "example", "description": "Test", "status": 2 }`. Empty id creates; existing UUID edits description/status only. Status 1/2/3 = enabled/disabled/retired. Form status may be numeric string or JSON integer; Fuddle encodes number. `Row {id,name,detail,status,note}` deliberately is a read projection; later detailed editor contracts are operation-specific. IDs string (UUID or decimal uid). Unknown catalogue and malformed input rejected. Result `{ "ok": true, "data": { "catalogue": "providers", "rows": [], "notice": null } }`; write notice non-null, one committed row. Failure `{ "ok": false, "code": "database_error", "message": "..." }`; host `msg` alternative handled. Unknown result envelope displays error. All eight reads share bounded *category* enum, not arbitrary SQL; unpaginated small sandbox lists by CTO direction. No user-based authorization in this stage. No new tables.

## Deferred operations (planned, not registered)
Provider accounts create/update; credential provision/replace (exactly one active credential, atomic replacement); functions create/edit; model/deployment/capability register/edit (provider consistency and existing uniqueness); consumer create (method 2 service token generation per AIS script), revoke, session cancellation; grant create/update/revoke (provider/account/capability matching, no implicit legacy grant); overview and consumption queries; result and asset retrieval; grouped analysis. Use exact existing schema contracts. No invented admin routes registered in this release. Preserve user-entered values and local feedback in next dedicated editing workstreams; currently a failed write shows error and reload route rather than restoring form data.
