# AIS-ADM-05 — Resource administration contracts

## Architecture and UI
Extend the ADM-04 provisioning tree, retaining the existing independent `#ais-provision-editor` region, CSS, and mobile focus behaviour. Model identities remain shared roots. Deployment actions belong beneath the provider's `pd:<uid>` group. Capability creation belongs to the deployment, and modification to its capability node. No primary menu additions. The editor uses the same panel/form/status components as ADM-04; `Admin.elm` exposes its existing helpers for reuse. Activity, Overview, tree projection and ADM-04 account/credential writes are unchanged. All domain processing stays server-side.

## Identities and mutability
| Entity | Authoritative key | Creation fields | Editable fields |
|---|---|---|---|
| Model | developer, name, revision | all + status | status |
| Deployment | provider, wire_model, protocol, region | key + model FK + status | status |
| Capability | deployment, function | key + label, constraints, status | constraints, status |
Model/deployment/capability internal IDs are PostgreSQL bigint. The server parses canonical decimal strings into Int64, never a floating point value. Provider and function IDs are int4 in the source schema; the query resolves them via their owning table, with comparisons to int8 inputs. All IDs and counts crossing JSON remain strings. No changes to external UUIDs. The editor opens from actual tree node keys; independent model root uses newModel/0 only.

The identity decisions preserve grant references and avoid silently changing the meaning of an existing resource. A deployment cannot be reassigned to a different model; a capability cannot be reassigned to a different function. The schema's unique constraint on (deployment_fk,function_fk) means two capability labels cannot share the same deployment/function pair. Disabled or retired existing capabilities also occupy that pair; reconfigure the existing entry instead of creating a duplicate. The provider-specific selector excludes occupied function pairs, including retired capabilities. All creations use `ON CONFLICT (...) DO NOTHING` to avoid replacing existing data. Status changes are explicit, noncascading, and reversible. The application rejects creation with a retired provider/model/deployment/function as applicable, but disabled entities are allowed for staged setup. Current eligibility comes exclusively from `ais_resource_description`; no independent eligibility calculation in production.

## Protocol and constraints
The actual wire model and protocol must be selected for the AI Server adapter, not invented by the Wapp. The current bootstrap script `Support/ais01_bootstrap_openai.sql` supplies an example protocol `openai.responses` and capability `generate`; its example constraints object includes `operations` and `qualification` keys. These are examples, not a universal list or guarantee of support. `Service.Authorization` checks protocol/adapter conditions and the structured OpenAI path checks `structured-generation`. The editor stores the supplied JSON object and does not implement or assert the provider's runtime semantics. `{}` is valid structural input; a provider may need more specific constraints. No external provider requests are issued.

## Native/Fuddle boundary
`aisResourceEditor` -> `aisrvadmin.app.getResourceEditor` -> `aisResourceEditor.loaded` -> `#ais-provision-editor`.
`aisResourceSave` -> `aisrvadmin.app.saveResource` -> `aisResourceSave.loaded` -> `#ais-provision-editor`.

Editor request `{ "kind":"newModel", "id":"0" }` or one of `model`, `newDeployment`, `deployment`, `newCapability`, `capability` with the corresponding positive ID. For `newDeployment` ID is provider uid; `newCapability` ID is deployment uid. Read projection includes flat identity, configuration, selectedLabel, choices (scoped options), and four related counts. SQL projects JSON text, Haskell decodes typed Editor and checks kind/identity, then Fuddle decodes typed nested records. Choices are only returned for creation. Related counts use a single statement snapshot and include all associated grant statuses; eligible counts use the actual view. For capability, relatedDeployments counts its one parent. New entities have zero associated counts. No secrets or request payloads selected.

Commands (all have integer `status` 1/2/3; IDs strings):
| operation | fields besides status |
|---|---|
| createModel | developer, modelName, revision |
| setModelStatus | entityId |
| createDeployment | parentId (provider), choiceId (model), wireModel, protocol, region |
| setDeploymentStatus | parentId (provider), entityId |
| createCapability | parentId (deployment), choiceId (function), capability, constraints |
| updateCapability | parentId (deployment), entityId, constraints |
`constraints` is JSON text parsed and validated as object in Native, cast to jsonb in SQL. Writes have one atomic parameterised statement; composite FK and unique constraints protect database identity. Account/credential transaction code remains unchanged. No partial success. On DB error acknowledgement may be uncertain; reopen/reload before retry. The committed response reuses `Admin.Types.Commit` with kind model/deployment/capability and decimal ID. Its dedicated Resource commit view opens the same resource editor, not the account/function editor. No post-write read is mixed into commit acknowledgement.

## Qualification and later migration
Haskell command parsing and typed JSON contract tests extend the existing Native test suite. `ci/check_05.hs` validates all prior plus new route/export/projection associations. `ci/qualify_05.hs` extracts actual Hasql-TH SQL, prepares all seven statements and exercises the fixture or read-only schema. SQL fixture models only the relevant eligibility conditions; complete eligibility is qualified against the installed view during manual tests. See validation checklist. No new DB structures are required. Native Resource operations can later be moved to AI Server management API without modifying Fuddle forms or action contracts.
