# AIS-ADM-04 qualification

## Performed in delivery environment

- Refreshed GitHub tree after the team pushed AIS-ADM-03. Baseline copies match Git blob hashes for all modified paths. No live repo changes.
- Public Wapp example patch and incremental overlay checked statically; previous config functions retained.
- Native/Fuddle field, route/export/target and module associations inspected. JavaScript syntax checked with Node.
- Chromium static layout fixture with the delivered CSS: 1440×900, 1024×768, 390×844 and 320×640, dark and light themes. Grid summary applied despite shared summary selector, nested entry borders zero, nonzero column gap, no document horizontal overflow. Screenshot is from this fixture, not live Fuddle.

## To execute in development environment

GHC, Stack, Elm, PostgreSQL and the EasyWordy runtime are not present here; no Haskell compilation, Hasql-TH generation, PostgreSQL execution, Elm compilation or real WebSocket acceptance is claimed. Run:

```
runghc ci/check_04.hs
runghc ci/qualify_04.hs --fixture "$TEST_DB"
runghc ci/qualify_04.hs --live "$TEST_DB"
cd Native
stack build --test --no-run-tests
stack test aisrvadmin-native
```

Fixture mode shadows the four database tables with temp tables and runs the exact embedded Hasql-TH SQL using prepared statements inside a rollback transaction. It checks creation defaults, duplicate account and function registration, wrong parent, immutable function label, function field and category updates, initial install, duplicate install refusal, wrong-parent rotation, ambiguous active set repair, absence of secret values in returned JSON, legacy/retired account restrictions, idempotent disable and preservation of history. Live mode prepares the statements and explains the read projection inside a read-only transaction; it does not perform production writes. The fixture exercises the SQL directly, not Hasql.Transaction's rollback and locking behavior, which must be qualified in the live Native sandbox. Native contract tests additionally exercise typed input validation and projection round-trips. The prior check_03.hs asserts an exact route set, so use check_04.hs now. No new Python utilities supplied.

## Manual Wapp acceptance

1. Open Provisioning with a real provider catalogue; check separate columns, tree depth, count, status, focus, no repeated kinds, long names, and light/dark at 320/390/1024/1440 widths. Verify Overview and Activity regression smoke tests.
2. Expand provider with no accounts/functions. Add each from the empty branch. Confirm disabled default, parent and persisted identity. Duplicate same-provider names/labels must reject; same name across providers allowed. Verify function label read-only on edit; update categories, endpoint and rule text; status changes reflected after reload.
3. Open an account, install synthetic key, reopen; only metadata shown. Try duplicate installation through Native test call, verify no modification. Rotate a key, inspect disabled old record. Seed two active synthetic keys, replace, verify one remains active. Disable, confirm no active record; reinstall. Verify API-key value is not echoed in resulting HTML or application error responses. Confirm legacy OAuth2 cannot install a new key via this flow.
4. Test grant eligibility view before/after account status, credential installation, rotation and disable using an otherwise eligible fixture resource. No mutation should cascade into grants or capabilities. No inference calls should occur.
5. Verify reload semantics (tree is intentionally stale after edit until reloaded), simultaneous actions on separate accounts, and overlapping swaps. If a connection failure occurs around commit, reload and inspect the database before retrying.
