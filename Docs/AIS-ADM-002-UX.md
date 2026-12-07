# AiSrvAdmin — UX specification and visual system

AI Operations Observatory: midnight navy, cyan active signal, slate surfaces, semantic green/amber, compact rows with explicit status. Light theme uses deliberately different contrast tokens. No ornamental graphics, numerical section padding or repeated banners. System font fallback. The EBG cognitive necessity and control-result proximity rules govern all views.

## Navigation
Administration is the opening experience, not a dashboard. Eight catalogue entry points map to the actual provider/account/function/model/deployment/capability/consumer/grant entities. Intelligence navigation appears second: Overview, Consumption, Results, Analysis. In this first Wapp the latter four open a concise planned view; no mock metrics presented as live. The standalone Prototype has synthetic examples of these screens to support UX review. On narrow viewports navigation uses locally scrollable strips rather than a page-wide overflow. Native details disclosures reveal identity and provider form; form and submit are adjacent. Reload full catalogue after write. Keep application header, connection owner and navigation outside the swap region.

## Tasks and target behaviours
| Task | First delivery | Next admin work |
|---|---|---|
| Find provider and change description/status | Real catalogue, inline Configure, save then committed record | Impact preview and linked detail |
| Register provider | Inline form, default disabled | Guided account and function setup |
| Review provider accounts / functions | Real metadata, credential count only | Create/edit/rotation and supported parameters |
| Review models, deployments, capabilities | Real metadata and IDs | Configure and register linked resources |
| Review consumers and grants | Real metadata and catalogue eligibility | Provision consumers, grant and revoke, explain blockers |
| View dashboard and usage | Prototype only | Actual observations |
| Inspect inference results and analysis | Prototype only | Later phase |

## Prototype vs Wapp
Prototype is standalone design review, not a second implementation or DB client. All example content is generated ahead of time; JS only switches example panels and demonstrates a nonpersistent form interaction. Wapp Fuddle renders all live rows from Native. Use the supplied CSS in both. No browser-side simulation is called by the Wapp. Initial fixture numbers represent a small sandbox dataset, not benchmarks.

## Review tasks
Desktop 1440x900, smartphone 390x844 and 320x640; register provider, locate provider accounts, inspect model revision, read eligibility, switch theme, open future workspace. Confirm local control/results, no page overflow and understandable empty/error states. Record user friction; revise before larger implementation. No performance pass gate in early phase.
