# AIS-ADM-02 — Verification and acceptance record

7 December 2026. Delivery environment and actual team deployment are different. The following statuses refer to ADM-02 only, not the team's successful ADM-00/01 tests.

| Check | Status | Evidence / qualification |
|---|---|---|
| Inspected repository revisions | Passed | AI Server and AiSrvAdmin main trees fetched; current code/schema inspected |
| Reconstructed baseline files / .ex patch | Passed | Existing local ADM-00/01 source matched Git blob hashes for edited files; exact `.ex` hash `0c7d1c9ddb9cf25f3a7f31c4e445a9a6d3d291b6`; patch check and application in reconstructed tree |
| Static route/export/swap associations | Passed | `python3 tests/check_contract.py`; 5 callable actions, 3 Native exports, 8 original catalogue SQL branches; `.ex` only |
| Static projection field associations and fixture invariants | Passed | `python3 tests/check_overview_contract.py` (not runtime execution) |
| SQL harness construction | Passed | `python3 tests/check_overview_db.py --emit`; generated exact embedded SQL with parameters substituted, plus clock-frozen boundary case |
| Python syntax | Passed | `py_compile` on two new Python tests |
| JS test runner syntax | Passed | `node --check tests/run_overview_elm.js` |
| Native compilation and test suite | Pending | No GHC/Stack/installed EasyWordy package universe here; `stack build` / `stack test` in team's workspace |
| Fuddle compilation / decoder execution | Pending | No Elm and matching support libraries here; compile and run `Tests.Overview` in team's workspace |
| Actual PostgreSQL statement execution | Pending | No PostgreSQL executable or team DB connection here; run both provided psql harness modes |
| Native plugin load / actual WebSocket swaps | Pending | Team EasyWordy runtime required; exercise refresh, navigation, error, reconnect and overlapping actions |
| Visual / mobile / accessibility qualification | Pending | New Wapp view not compiled or browser-executed here; review live rendered view at representative sizes and themes |

The SQL fixture harness uses temp relations with only the required columns and a rollback; it does not replace or mutate the real AI Server schema. The separate `--live` check uses the actual installed schema in a read-only transaction. Test cases cover empty data, four periods, multiple response rows, failure then response, latest timeout/error, kind 1 ambiguity, reply/replay without response, old unresolved requests, future data, structured completed/failed/unknown/running/overdue, mixed attribution, credential configuration, grants, conservation, exact time boundaries and non-UTC durations. Those are supplied executable tests, not reported as passed until PostgreSQL is available. The JSON example used in static checks is synthetic, not an observed query result.

No automatic periodic refresh in this delivery. No assertion of verified response correlation, queue status, provider health, access enforcement, performance or production suitability. Confirm legacy writer timezone consistent with reader connection and review current-function fallback policy. Report SQL/Elm/compiler errors with module and line; retain prior working scaffold if local package/runtime versions differ.
