# Qualification record — AIS-ADM-00/01

## Executed during delivery
- `python tests/check_contract.py`: PASS (static YAML/action/export/target associations; 8 read branches; app identity; browser transport boundary; dependency JSON). This is not a compiler or SQL test.
- `node --check Wapp/resources/js/aisrvadmin-ui.js` and `node --check Prototype/prototype.js`: PASS.
- `python tests/check_prototype.py`: PASS in Chromium at 1440x900, 390x844 and 320x640. All 12 prototype views, example edit and registration form feedback, theme toggle, no document horizontal overflow, no page errors. The harness inlines the exact released assets into the prototype HTML. Direct file and local HTTP navigations were blocked by this environment's browser policy (`ERR_BLOCKED_BY_ADMINISTRATOR`), so neither local-file nor HTTP publication was independently verified. Not a live Wapp test.

## Pending in the development workspace
GHC, Stack, Elm and PostgreSQL client/server and the installed Fuddle/EasyWordy package universe were not available in the delivery environment. Git network access was unavailable; the reference repository sources were inspected using the GitHub connector. Source-level compatibility was checked against those files, not compiled. The original active scaffold is adapted in the archive; the exact copy script can restore the team's shared scaffold. The known native registry ABI and runtime readiness/HTML swap behaviour must be qualified in the actual installation.

| Check | Procedure | Required observation |
|---|---|---|
| Schema | `psql "$TEST_DB" -f Support/check-schema.sql` | All EXP-01 read paths present |
| Fixture | Apply `Support/lab.sql` once; `Support/check-lab.sql` | One eligible lab grant; disabling provider removes eligibility; rollback |
| Native | `stack build aisrvadmin-native` / `stack test aisrvadmin-native` in matching host workspace | Compiled SQL and pure contract cases |
| Fuddle | Compile BuildPage and DynRoutes against installed Lib | No Elm errors; correct published artifacts |
| Loader | Existing plugin build and installation | Registered exports resolve exactly |
| Live read | Open every catalogue, compare against SQL | Expected rows; explicit empty/error |
| Live write | Create test provider, duplicate name, edit description/status and reload | Committed DB values; duplicate rejected; old name remains unchanged |
| Live swaps | Inspect WS requests/replies, repeated navigation and form submission | Correct target restored; subsequent controls invocable |
| Overlapping replies | Change categories quickly | Record actual host behaviour; stale-response protection not yet qualified |
| Connection loss | Interrupt during read and write | Reconnect and inspect authoritative state; no application automatic replay |
| Mobile | Actual deployed Wapp at 320/390/1440 CSS px | Local controls and feedback; shared gate opens workspace |

No security, RLS, audit, permission, index or performance gate until feature validation, per CTO direction. Ordinary SQL and data integrity remain required. Use only the development sandbox. No deployment or paid inference performed. This release is source-delivered, not integration-qualified.
