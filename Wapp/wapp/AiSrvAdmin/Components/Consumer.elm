module AiSrvAdmin.Components.Consumer exposing (openButton, editorView, commitView)

import Html.String as H exposing (Html)
import Html.String.Attributes as A
import Html.Htmx as Mx
import AiSrvAdmin.Domain.Consumer as D
import AiSrvAdmin.Components.Admin as Admin
import AiSrvAdmin.Components.Ui as Ui

openButton : String -> String -> String -> Html msg
openButton kind ident label = H.button
    (Mx.invokeWithSwap "#ais-provision-editor" "aisConsumerEditor" [("kind",Mx.strL kind),("id",Mx.strL ident)] [A.type_ "button",A.class "ais-tree-action"])
    [H.text label]

form : D.Identity -> String -> List (Html msg) -> Html msg
form i operation fields = H.form (Mx.invokeWithSwap "#ais-provision-editor" "aisConsumerSave" [] [A.class "ais-form ais-admin-form",A.attribute "method" "post"])
    ([Admin.hidden "operation" operation,Admin.hidden "consumerId" i.consumerId,Admin.hidden "entityId" i.entityId] ++ fields)

note : String -> Html msg
note t = H.p [A.class "ais-note"] [H.text t]

confirm : D.Identity -> String -> String -> String -> Html msg
confirm i op label explanation = H.node "details" [A.class "ais-admin-disclosure"]
    [H.node "summary" [] [H.text label],note explanation,form i op [Admin.submit ("Confirm " ++ label)]]

methodLabel : Int -> String
methodLabel m = case m of
    1 -> "Legacy exact verifier"
    2 -> "Service token (SHA-256)"
    _ -> "Unknown method " ++ String.fromInt m

authRow : D.Auth -> Html msg
authRow a = H.li [A.class "ais-credential-row"]
    [H.div [] [H.strong [] [H.text (methodLabel a.authMethod)],note a.authCreated],Ui.status a.authStatus,note ("Record " ++ a.authId)]

consumerEditor : D.Editor -> List (Html msg)
consumerEditor e =
    let
        i = e.identity
        active = List.length (List.filter (\a -> a.authStatus == 1) e.authRecords)
        tokenAction = if active == 0 then confirm i "issueToken" "issue service token" "A new token is displayed once after commit. Previously recorded sessions are cancelled. Copy it before leaving this editor. A disabled account cannot authenticate until enabled."
            else confirm i "rotateToken" "replace active credentials" "All active authentication records are disabled and recorded sessions cancelled. One new service token is issued and displayed once."
    in
    if i.editorKind == "newConsumer" then
        [form i "createConsumer" [Admin.field "name" "Consumer login name" i.consumerName 255 False,Admin.statusField i.entityStatus,Admin.submit "Register consumer"]
        ,note "Registration creates the account only. Issue a service token separately. The login name is fixed after registration."]
    else
        [H.h3 [] [H.text i.consumerName]
        ,note (e.impact.configuredGrants ++ " configured grants · " ++ e.impact.eligibleGrants ++ " currently eligible")
        ,form i "setConsumerStatus" [Admin.statusField i.entityStatus,note "Disabling or retiring revokes all active authentication and cancels recorded sessions. Re-enabling does not restore them.",Admin.submit "Save consumer status"]
        ,H.section [A.class "ais-credential-section"]
            ([H.h3 [] [H.text "Authentication"],note (String.fromInt active ++ " active records")
            ,if List.isEmpty e.authRecords then note "No authentication history." else H.ul [A.class "ais-credential-list"] (List.map authRow e.authRecords)]
            ++ (if i.entityStatus /= 3 then [tokenAction] else [note "Retired consumers must be re-enabled before issuing a token."])
            ++ (if active > 0 then [confirm i "revokeTokens" "revoke active credentials" "All active authentication records are disabled and recorded sessions cancelled. Grants are retained but become ineligible."] else []))
        ,H.section [A.class "ais-credential-section"]
            [H.h3 [] [H.text "Sessions"],note (e.impact.uncancelledSessions ++ " recorded uncancelled sessions (not a live connection count).")
            ,confirm i "cancelSessions" "cancel recorded sessions" "Existing recorded sessions are cancelled; active credentials are retained, so new authentication remains possible."]
        ,if i.entityStatus == 3 then note "New grants cannot be created for a retired consumer." else openButton "newGrant" i.consumerId "+ Add resource grant"]

choiceField : List D.Choice -> Html msg
choiceField choices = H.label [A.class "ais-field"]
    [H.span [] [H.text "Capability / provider account"],H.select [A.name "choiceId",A.attribute "required" ""]
        (H.option [A.value "",A.selected True] [H.text "Select a resource and account"] :: List.map (\c -> H.option [A.value c.choiceId] [H.text (c.choiceLabel ++ (if c.choiceReady then " — prerequisites ready" else " — staged / prerequisites missing"))]) choices)]

limitField : String -> Html msg
limitField value = H.label [A.class "ais-field"]
    [H.span [] [H.text "Maximum output tokens (optional)"],H.input [A.name "outputLimit",A.type_ "text",A.value value,A.attribute "inputmode" "numeric",A.attribute "maxlength" "10",A.attribute "placeholder" "No grant-level ceiling"] []]

grantEditor : D.Editor -> List (Html msg)
grantEditor e =
    let
        i = e.identity
        g = e.grant
        common = [limitField g.outputLimit,Admin.statusField i.entityStatus]
        explanation = note "Enabled is a local grant status, not proof of eligibility. All parent resources and credentials must also be enabled and valid. Blank token ceiling means no limit at this grant layer; it does not override provider limits."
    in
    if i.editorKind == "newGrant" then
        if List.isEmpty e.choices then [note "No unassigned, non-retired capability/account pairs are available. Configure resources in their provider branches or inspect existing grants."] else
            [form i "createGrant" ([choiceField e.choices] ++ common ++ [Admin.submit "Register resource grant"]),explanation]
    else
        [H.h3 [] [H.text g.resourceLabel],note (if g.eligible then "Currently catalogue eligible" else "Currently not catalogue eligible")
        ,form i "updateGrant" (common ++ [Admin.submit "Save resource grant"]),explanation
        ,note "Consumer, capability and provider account are fixed. Disable or retire this grant and register a different pair when needed."]

editorView : D.Editor -> Html msg
editorView e =
    let
        k = e.identity.editorKind
        title = case k of
            "newConsumer" -> "Register consumer"
            "consumer" -> "Configure consumer"
            "newGrant" -> "Add resource grant"
            _ -> "Configure resource grant"
        body = if List.member k ["newConsumer","consumer"] then consumerEditor e else grantEditor e
    in
    Admin.panel True ([H.header [A.class "ais-admin-heading"] [note (if k=="newConsumer" then "Consumers" else e.identity.consumerName),H.h2 [] [H.text title]]] ++ body)

commitView : D.Commit -> Html msg
commitView c = Admin.panel True
    ([H.h2 [] [H.text "Change committed"],H.p [A.class "ais-feedback",A.attribute "role" "status"] [H.text c.committedMessage]]
    ++ (case c.oneTimeToken of
            Nothing -> []
            Just token ->
                [H.h3 [] [H.text "One-time service token"],note "Copy this value now and store it securely. It cannot be retrieved again. If lost, rotate the token."
                ,H.label [A.class "ais-field"] [H.span [] [H.text "Service token"],H.textarea [A.attribute "readonly" "",A.attribute "rows" "3",A.attribute "spellcheck" "false",A.attribute "autocomplete" "off"] [H.text token]]])
    ++ [note "The tree retains its previous snapshot until reloaded.",H.div [A.class "ais-inline"] [openButton c.committedKind c.committedId "Open saved configuration",Ui.provisionButton "Reload tree"]])
