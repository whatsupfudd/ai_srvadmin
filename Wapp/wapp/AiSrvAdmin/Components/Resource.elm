module AiSrvAdmin.Components.Resource exposing (openButton, editorView, commitView)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Domain.Resource as D
import AiSrvAdmin.Domain.Admin as AD
import AiSrvAdmin.Components.Admin as Admin
import AiSrvAdmin.Components.Ui as Ui

openButton : String -> String -> String -> Html msg
openButton kind ident label = H.button
    (Mx.invokeWithSwap "#ais-provision-editor" "aisResourceEditor" [("kind",Mx.strL kind),("id",Mx.strL ident)] [A.type_ "button",A.class "ais-tree-action"])
    [H.text label]

form : D.Identity -> String -> List (Html msg) -> Html msg
form i operation fields = H.form (Mx.invokeWithSwap "#ais-provision-editor" "aisResourceSave" [] [A.class "ais-form ais-admin-form",A.attribute "method" "post"])
    ([Admin.hidden "operation" operation,Admin.hidden "parentId" i.parentId,Admin.hidden "entityId" i.entityId] ++ fields)

-- Keep identity fields as text (including int8 IDs), never JS numbers.
choiceField : String -> List D.Choice -> Html msg
choiceField label choices = H.label [A.class "ais-field"]
    [H.span [] [H.text label], H.select [A.name "choiceId",A.attribute "required" ""]
        (H.option [A.value "",A.selected True] [H.text "Select a resource"] :: List.map (\c -> H.option [A.value c.choiceId] [H.text (c.choiceLabel ++ " — " ++ Ui.statusLabel c.choiceStatus)]) choices)]

note : String -> Html msg
note t = H.p [A.class "ais-note"] [H.text t]

identityLine : String -> String -> Html msg
identityLine label value = H.div [A.class "ais-field"] [H.span [A.class "ais-note"] [H.text label],H.strong [] [H.text (if String.isEmpty value then "—" else value)]]

impact : D.Impact -> Html msg
impact i = H.section [A.class "ais-credential-section"]
    [H.h3 [] [H.text "Related configuration"]
    ,H.p [] [H.text (i.relatedDeployments ++ " deployments · " ++ i.relatedCapabilities ++ " capabilities")]
    ,H.p [] [H.text (i.relatedGrants ++ " configured grants · " ++ i.eligibleGrants ++ " currently eligible")]
    ,note "Counts are from the editor snapshot, not a live health check or prediction. Status and constraint changes can affect future resource eligibility or invocation behaviour. Existing request snapshots and grant records are not rewritten."]

modelEditor : D.Editor -> List (Html msg)
modelEditor e =
    let
        i = e.identity
        c = e.configuration
        creating = i.editorKind == "newModel"
    in
    if creating then
        [form i "createModel" [Admin.field "developer" "Developer" c.developer 255 False,Admin.field "modelName" "Model name" c.modelName 255 False,Admin.field "revision" "Revision" c.revision 255 False,Admin.statusField i.entityStatus,Admin.submit "Register model"]
        ,note "A model identity is shared across providers. Register a distinct revision for a different model identity."]
    else
        [identityLine "Developer" c.developer,identityLine "Model name" c.modelName,identityLine "Revision" c.revision,impact e.impact
        ,form i "setModelStatus" [Admin.statusField i.entityStatus,Admin.submit "Save model status"],note "Developer, name and revision are fixed after registration."]

deploymentEditor : D.Editor -> List (Html msg)
deploymentEditor e =
    let
        i = e.identity
        c = e.configuration
    in
    if i.editorKind == "newDeployment" then
        if List.isEmpty e.choices then [note "No non-retired model identities are available. Register a model under Model identities, then reopen this editor."] else
            [form i "createDeployment" [choiceField "Model identity" e.choices,Admin.field "wireModel" "Provider wire model" c.wireModel 512 False,Admin.field "protocol" "Protocol / adapter identifier" c.protocol 255 False
            ,H.label [A.class "ais-field"] [H.span [] [H.text "Region (optional)"],H.input [A.name "region",A.type_ "text",A.value c.region,A.attribute "maxlength" "255"] []]
            ,Admin.statusField i.entityStatus,Admin.submit "Register deployment"],note "Use the provider's exact wire model and supported protocol. Registration does not implement or test an adapter."]
    else
        [identityLine "Model identity" e.selectedLabel,identityLine "Wire model" c.wireModel,identityLine "Protocol" c.protocol,identityLine "Region" c.region,impact e.impact
        ,form i "setDeploymentStatus" [Admin.statusField i.entityStatus,Admin.submit "Save deployment status"],note "Provider, model, wire model, protocol and region are fixed. Register a new deployment for a different identity."]

capabilityEditor : D.Editor -> List (Html msg)
capabilityEditor e =
    let
        i = e.identity
        c = e.configuration
        constraintField = Admin.area "constraints" "Constraints (JSON object)" c.constraints 32768
        explanation = note "Constraints are stored as a JSON object; provider-specific interpretation remains with AI Server. Changing constraints affects grants referencing this capability. It does not rewrite historical request snapshots."
    in
    if i.editorKind == "newCapability" then
        if List.isEmpty e.choices then [note "No unused non-retired service functions are available for this provider. Add a service function in its provider branch, or inspect existing capabilities."] else
            [form i "createCapability" [choiceField "Service function" e.choices,Admin.field "capability" "Capability label" c.capability 255 False,constraintField,Admin.statusField i.entityStatus,Admin.submit "Register capability"],explanation]
    else
        [identityLine "Service function" e.selectedLabel,identityLine "Capability" c.capability,impact e.impact
        ,form i "updateCapability" [constraintField,Admin.statusField i.entityStatus,Admin.submit "Save capability"],explanation,note "Deployment, service function and capability label are fixed after registration."]

editorView : D.Editor -> Html msg
editorView e =
    let
        k = e.identity.editorKind
        title = case k of
            "newModel" -> "Register model identity"
            "model" -> "Configure model identity"
            "newDeployment" -> "Add model deployment"
            "deployment" -> "Configure deployment"
            "newCapability" -> "Add capability"
            _ -> "Configure capability"
        body = if List.member k ["newModel","model"] then modelEditor e else if List.member k ["newDeployment","deployment"] then deploymentEditor e else capabilityEditor e
    in
    Admin.panel True ([H.header [A.class "ais-admin-heading"] [note e.identity.contextLabel,H.h2 [] [H.text title]]] ++ body)

commitView : AD.Commit -> Html msg
commitView c = Admin.panel True
    [H.h2 [] [H.text "Change committed"],H.p [A.class "ais-feedback",A.attribute "role" "status"] [H.text c.committedMessage]
    ,note "The tree retains its previous snapshot until reloaded."
    ,H.div [A.class "ais-inline"] [openButton c.committedKind c.committedId "Open saved configuration",Ui.provisionButton "Reload tree"]]
